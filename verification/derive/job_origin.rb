# frozen_string_literal: true
# Candidate sources under stable bindings and the frozen controller paths.
# Syntactic uniqueness alone does not establish dominance.
module JobOrigin
  extend self
  def all(n)
    [n] + n.compact_child_nodes.flat_map { all(_1) }
  end
  def covers(n,site)
    n && n.location.start_offset <= site.location.start_offset && site.location.end_offset <= n.location.end_offset
  end
  def successful(n,arg)
    case n
    when Prism::AndNode then successful(n.left,arg) || successful(n.right,arg)
    when Prism::CallNode then n.name == :save && n.receiver&.slice == arg.slice
    else false
    end
  end
  def derive(rows,path,site,arg,ledger,root)
    enclosing = rows.select { _1[:path] == path && covers(_1[:node],site) }
    raise unless enclosing.one?
    method = enclosing.first
    nodes = all(method[:node])
    deps = []
    deps << "set" if Prism::CallNode === site.receiver && site.receiver.name == :set
    if Prism::SelfNode === arg
      raise unless method[:key][1] == "instance"
      return [method[:key].first,"self",deps+["self_class"]]
    end
    ivar = Prism::InstanceVariableReadNode === arg
    raise unless ivar || Prism::LocalVariableReadNode === arg
    if ivar
      guard = nodes.find { |n| Prism::IfNode === n && covers(n.statements,site) && successful(n.predicate,arg) }
      raise "missing save #{site.slice}" unless guard
      deps += %w[save stable_ivar]
    else
      deps << "stable_local"
    end
    writes = nodes.select do |n|
      (ivar ? Prism::InstanceVariableWriteNode : Prism::LocalVariableWriteNode) === n &&
        n.name == arg.name && n.location.end_offset < site.location.start_offset
    end
    if writes.empty? && ivar
      cb = rows.select { _1[:key].first == method[:key].first && _1[:key].last == "find_user_story" }
      raise unless cb.one? && method[:key].last == "update" &&
        File.read("#{root}/#{path}").include?("before_action :find_user_story, only: [:destroy, :edit, :undelete, :update]")
      src = all(cb.first[:node]).find { Prism::InstanceVariableWriteNode === _1 && _1.name == arg.name }
      raise unless src && src.value.slice.scan("Story.where(").size == 2 && src.value.slice.scan(".first").size == 2
      return ["::Story",src.slice,deps+%w[callback nonnil_guard]]
    end
    raise unless writes.one?
    expr = writes.first.value
    raise unless Prism::CallNode === expr
    recv = expr.receiver
    model = case
    when expr.name == :new && Prism::ConstantReadNode === recv
      deps << "new"
      "::#{recv.name}"
    when [:new,:build].include?(expr.name) && Prism::CallNode === recv
      parent = recv.receiver.name.to_s
      assoc = recv.name.to_s
      raise unless %w[story mod_mail].include?(parent)
      parent_file = File.read("#{root}/app/models/#{parent}.rb")
      raise unless parent_file.match?(/^  has_many :#{assoc},/)
      deps << "association"
      "::"+assoc.delete_suffix("s").split("_").map(&:capitalize).join
    when !recv && expr.name == :find_comment
      target = rows.select { _1[:key] == [method[:key].first,"instance",expr.name.to_s] }
      raise unless target.one? && target.first[:slots].last[:index] == 57 && ledger[57].last == "::Comment?"
      deps += %w[finder57 nonnil_guard]
      ledger[57].last.delete_suffix("?")
    when recv&.slice == "Routes" && expr.name == :title_path
      deps << "route"
      "::String"
    else raise expr.slice
    end
    [model,writes.first.slice,deps]
  end
end

module JobOrigin
  # ① observation on pd1522 9f12f3bb-f7cd-4e7b-a488-e874affbb3e5.
  def builder(root,ledger,origin,deps)
    return unless origin.include?("mod_mail.mod_mail_messages.new")
    path = "#{__dir__}/fixtures/mod_mail_builder.json"
    raise unless Bridge133.sha(path) == "d3a19c070a77ff54f0b7ad4f2cc32a27167954fe3d9d17812f92985842bf3736"
    b = JSON.parse(File.read(path))
    site = b.fetch("site")
    file = "#{root}/#{site.fetch("path")}"
    raise unless Bridge133.sha(file) == site.fetch("sha") && b.fetch("verified") == false
    src = File.binread(file)
    raise unless src.lines[site.fetch("line")-1].include?("has_many :mod_mail_messages") &&
      b.fetch("key") == ["ModMail","mod_mail_messages"]
    expr = Prism.parse(origin).value.statements.body.first.value
    merge = expr.arguments.arguments.first
    raise unless expr.arguments.arguments.one? && !expr.block && merge.name == :merge &&
      merge.receiver.slice == "mod_mail_message_params" && merge.arguments.arguments.one? && !merge.block
    deps.concat(%w[builder_boot parameters180 parameters_merge unchanged_proxy])
    {parameters:ledger.fetch(180).last,mergeHash:Prism::HashNode === merge.arguments.arguments.first,
     aliasBuild:b.fetch("new") == b.fetch("build") && b["new"]["original"] == "build",
     noHooks:b.fetch("before_add").empty?,target:b.fetch("single"),observation:b}
  end
end
