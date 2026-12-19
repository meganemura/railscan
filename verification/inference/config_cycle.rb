# frozen_string_literal: true
require_relative "memo_scope"
module ConfigCycle
  module_function
  def classify(arg,parents,constants,restore)
    case arg
    when Prism::NilNode then :nil
    when Prism::StringNode then :string
    when Prism::ConstantReadNode
      :string if constants.include?(arg.name)
    when Prism::SplatNode
      :restore if restore && Prism::InstanceVariableReadNode === arg.expression && arg.expression.name==restore
    when Prism::LocalVariableReadNode
      block = arg
      block = parents[block] until !block || Prism::BlockNode === block
      return unless block && block.parameters&.parameters&.requireds&.first&.name==arg.name
      return unless block.body&.body&.first.equal?(parents[parents[arg]])
      send = parents[block]
      return unless Prism::CallNode === send && send.name==:each && !send.arguments
      case send.receiver
      when Prism::ArrayNode
        :string if send.receiver.elements.all? { Prism::StringNode === _1 }
      when Prism::HashNode
        :string if block.parameters.parameters.requireds.size==2 && send.receiver.elements.all? { Prism::AssocNode === _1 && Prism::StringNode === _1.key }
      end
    end
  end

  def solve(rows)
    return if rows.empty? || rows.any? { !%i[string nil restore].include?(_1) }
    values = [:nil,:string] # ENV[key].presence
    saved = []
    loop do
      before = [values,saved]
      saved = saved | values
      values = values | (rows - [:restore])
      values |= saved if rows.include?(:restore)
      break if before==[values,saved]
    end
    {storage:values,snapshot:saved,truthy:values-[:nil]}
  end

  def lifecycle(node,parents,kind)
    statements = parents[node]
    return unless Prism::StatementsNode === statements && statements.body.size==1
    block = parents[statements]
    return unless Prism::BlockNode === block && !block.parameters
    hook = parents[block]
    return unless Prism::CallNode === hook && hook.name==kind && !hook.arguments && !hook.safe_navigation?
    body = parents[hook]
    fn = parents[body]
    return unless Prism::DefNode === fn && Prism::SelfNode === fn.receiver && fn.name==:included
    return unless fn.parameters&.requireds&.size==1 && Prism::RequiredParameterNode === fn.parameters.requireds.first
    return unless Prism::LocalVariableReadNode === hook.receiver && hook.receiver.name==fn.parameters.requireds.first.name
    [fn,hook.location.start_offset]
  end

  def collect(texts,path,helper)
    parents = {}
    paths = {}
    nodes = []
    texts.each do |file,text|
      next unless text.include?(helper) || text.include?(path) || text.include?("values_at(")
      return unless file.end_with?(".rb")
      t = Prism.parse(text)
      return unless t.success?
      q = [t.value]
      q.each do |n|
        paths[n] = file
        n.compact_child_nodes.each { |c| parents[c]=n; q << c }
      end
      nodes.concat(q)
    end
    defs = nodes.grep(Prism::DefNode).select { _1.name.to_s==helper }
    return unless defs.size==1
    fn = defs.first
    first = fn.parameters&.optionals&.first
    return unless first && fn.parameters.requireds.empty?
    constants = nodes.grep(Prism::ConstantWriteNode).group_by(&:name).select { |_,v| v.size==1 && Prism::StringNode === v.first.value }.keys
    return unless classify(first.value,parents,constants,nil)==:string
    group,_,field = path.rpartition(".")
    writes = nodes.grep(Prism::CallNode).select { |n| n.name.to_s==field+"=" && ["config."+group,"Rails.configuration."+group].include?(n.receiver&.slice) }
    return unless writes.size==2 && writes.all? { _1.arguments&.arguments&.size==1 }
    env = writes.find { _1.arguments.arguments.first.slice.match?(/\AENV\["\w+"\]\.presence\z/) }
    return unless env && (writes-[env]).first.equal?(fn.body.body.first)
    arg = fn.body.body.first.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.name==first.name
    saves = nodes.grep(Prism::InstanceVariableWriteNode).select do |n|
      call = n.value
      Prism::CallNode === call && call.name==:values_at && call.receiver&.slice=="Rails.configuration."+group && call.arguments.arguments.first.slice==":"+field
    end
    return unless saves.size==1
    save = saves.first
    return unless texts.values.sum { _1.scan(/#{Regexp.escape(save.name.to_s)}\b/).size }==2
    calls = nodes.grep(Prism::CallNode).select { _1.name.to_s==helper }
    return unless texts.values.sum { _1.scan(/\b#{Regexp.escape(helper)}\b/).size }==calls.size+1
    rows = calls.map do |n|
      return if n.receiver || n.block
      value = n.arguments ? classify(n.arguments.arguments.first,parents,constants,save.name) : :string
      {path:paths[n],line:n.location.start_line,value:}
    end
    result = solve(rows.map { _1[:value] }) or return
    indexes = rows.each_index.select { |i| rows[i][:value]==:restore }
    return unless indexes.size==1
    setup,first_site = lifecycle(save,parents,:setup)
    teardown,last_site = lifecycle(calls[indexes.first],parents,:teardown)
    return unless setup && setup.equal?(teardown) && first_site<last_site && paths[setup]==paths[fn]
    return unless parents[setup].equal?(parents[fn])
    result[:hooks] = [first_site,last_site]
    {result:,rows:,param:first.name,source:paths[fn],writes:writes.map { [paths[_1],_1.location.start_line] },snapshot:save.name}
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,helper,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    s = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(s)==sha
    [file,s]
  end
  proof = ConfigCycle.collect(texts,path,helper) or raise "open configuration"
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |file,src|
    next unless file.end_with?(".rb") && (file==proof[:source] || src.include?("Rails.configuration."+path))
    t = Prism.parse(src)
    t.value.statements.body.grep(Prism::ModuleNode).each do |mod|
      next unless Prism::StatementsNode === mod.body
      owner = mod.constant_path.slice
      rel = file.sub(%r{\A(?:app/models|test/test_helpers)/},"").sub(/\.rb$/,".rbs")
      sigfile = File.join(root,"sig/sigfactory",rel)
      next unless File.file?(sigfile)
      sig = File.read(sigfile)
      next unless sig.lines[1].start_with?("module ::#{owner}")
      mod.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
        if fn.name.to_s==helper && file==proof[:source]
          name = helper
          from = "?untyped #{proof[:param]}"
          to = "?::String? #{proof[:param]}"
        else
          next unless Prism::StatementsNode === fn.body && fn.body.body.size==1
          branch = fn.body.body.first
          next unless Prism::IfNode === branch && branch.statements&.body&.size==1
          guard = branch.predicate
          next unless Prism::LocalVariableWriteNode === guard && guard.value.slice=="Rails.configuration."+path
          call = branch.statements.body.first
          next unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.size==1
          arg = call.arguments.arguments.first
          next unless Prism::LocalVariableReadNode === arg && arg.name==guard.name
          name = call.name.to_s
          next unless texts.values.sum { _1.scan(/\b#{Regexp.escape(name)}\s*\(/).size }==2
          from = "(untyped "
          to = "(::String "
        end
        key = [owner,"instance",name]
        old = sig.lines.map(&:chomp).find { _1.match?(/^  (?:private )?def #{Regexp.escape(name)}: /) && _1.include?(from) } or next
        entry = data["evidence"].find { _1["key"]==key }
        next if entry && entry["after"]!=old
        unless entry
          entry = {"key"=>key,"before"=>old,"boot"=>data["boot"],"origin"=>{"edges"=>[]}}
          data["evidence"] << entry
        end
        fresh = old.sub(from,to)
        entry["after"]=fresh
        entry["origin"]["config"] = {file:,path:,proof:,assumes:"closed configuration writers, standard ENV and Rails config, setup before matching teardown, no external calls, alternate constant bindings or snapshot mutation; rebuild on source or boot changes"}
        sig = sig.sub(old,fresh)
        dst = File.join(out,rel)
        FileUtils.mkdir_p(File.dirname(dst))
        File.write(dst,sig)
        p [key,fresh]
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
