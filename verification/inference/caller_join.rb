# frozen_string_literal: true
require_relative "guarded_inputs"

module CallerJoin
  module_function

  def source(n,parents,calls,contracts)
    arg = n.arguments&.arguments
    return unless arg&.one? && !n.receiver && !n.block
    read = arg.first
    return unless Prism::LocalVariableReadNode === read || Prism::InstanceVariableReadNode === read
    stmts = parents[n]
    return unless Prism::StatementsNode === stmts
    i = stmts.body.index(n)
    cond = parents[stmts]
    guarded = i.zero? && Prism::IfNode === cond && cond.statements.equal?(stmts)
    return if i.zero? && !guarded
    write = guarded ? cond.predicate : stmts.body[i-1]
    return unless (Prism::LocalVariableReadNode === read && Prism::LocalVariableWriteNode === write && read.depth == write.depth) ||
      (Prism::InstanceVariableReadNode === read && Prism::InstanceVariableWriteNode === write)
    return unless write.name == read.name
    rhs = write.value
    return unless Prism::CallNode === rhs && rhs.receiver && !rhs.block && !rhs.safe_navigation?
    decl,type = calls[[rhs.location.start_offset,rhs.location.end_offset,rhs.name.to_s]]
    return unless decl
    key = AlignedExit.key(decl)
    contract = contracts[key]
    if guarded && decl == "::ActiveRecord::Relation#authenticate_by" && rhs.name == :authenticate_by
      scope,result = AlignedExit.lookup(rhs.receiver,calls)
      model = result&.match(/\A(::[A-Z]\w*(?:::[A-Z]\w*)*)::ActiveRecord_Relation\z/)&.[](1)
      return unless model && scope.start_with?(model+".") && rhs.receiver.receiver&.slice == model.delete_prefix("::")
      contract = contracts[AlignedExit.key(scope)]
      return unless contract && contract[:types].uniq == [result]
      return unless rhs.arguments&.arguments&.one? && Prism::KeywordHashNode === rhs.arguments.arguments.first
      return {type:model,decl:,scope:,contract:,rule:"Rails scoped authenticate_by succeeds only with the scope model"}
    end
    return unless contract && contract[:types].uniq.one?
    if guarded && (m = /\A\((::[A-Z]\w*(?:::[A-Z]\w*)*) \| nil\)\z/.match(type))
      return unless ["#{m[1]} | nil","#{m[1]}?"].include?(contract[:types].first)
      return {type:m[1],decl:,contract:,rule:"truthy reader result"}
    end
    return unless contract[:types].first == type && type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    if rhs.name == :create!
      return unless rhs.arguments&.arguments&.one?
      input = AlignedExit.witness(rhs.arguments.arguments.first,calls,contracts)
      return unless input && input[:type] == "::ActionController::Parameters"
    end
    {type:,decl:,contract:,input:,rule:"adjacent assignment, single result"}
  end

  def collect(texts,aligned,contracts)
    groups = Hash.new { |h,k| h[k]=[] }
    aligned.each do |row|
      path = row.fetch("path")
      next unless path.start_with?("app/controllers/")
      src = texts.fetch(path)
      raise unless Digest::SHA256.hexdigest(src) == row["sha"]
      tree = Prism.parse(src)
      next unless tree.success?
      parents = {}
      queue = [tree.value]
      calls = {}
      row["pairs"].group_by(&:first).each do |k,hits|
        next unless hits.one?
        _,x,y = hits.first
        cols = %w[kind method_decls return_type]
        next unless x.values_at(*cols)==y.values_at(*cols) && x["kind"]=="typed" && x["method_decls"]&.one?
        calls[k] = [x["method_decls"].first,x["return_type"]]
      end
      queue.each do |n|
        n.compact_child_nodes.each { |c| parents[c]=n; queue << c }
        next unless Prism::CallNode === n && n.arguments
        site = [n.location.start_offset,n.location.end_offset,n.name.to_s]
        decl = calls[site]&.first or next
        next unless decl.end_with?("##{n.name}")
        proof = source(n,parents,calls,contracts) or next
        groups[AlignedExit.key(decl)] << proof.merge(path:,site:)
      end
    end
    groups.select do |(_,_,name),rows|
      rows.size >= 2 && rows.map { _1[:type] }.uniq.one? &&
        texts.values.sum { _1.scan(/(?<![[:alnum:]_])#{Regexp.escape(name)}(?![[:alnum:]_])/).size } == rows.size+1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,app,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  dir = File.join(root,"sig/sigfactory")
  raise "missing boot RBS" unless File.directory?(dir)
  contracts = AlignedExit.contracts(dir)
  raise "empty boot RBS" if contracts.empty?
  groups = CallerJoin.collect(texts,JSON.parse(File.read(aligned)),contracts)
  Dir["#{dir}/**/*.rbs"].each do |file|
    sig = File.read(file)
    groups.each do |key,rows|
      owner,_,name = key
      next unless sig.scan(/^(?:module|class) /).one? && sig.match?(/^(class|module) ::#{Regexp.escape(owner)}(?: |$)/)
      next unless contracts[key]&.dig(:types)&.one?
      old = sig[/^  private def #{Regexp.escape(name)}: (\(untyped \w+\) .*)$/,1] or next
      next if data["evidence"].any? { _1["key"]==key }
      fresh = old.sub("untyped ",rows.first[:type]+" ")
      sig = sig.sub("  private def #{name}: #{old}","  private def #{name}: #{fresh}")
      dst = File.join(out,file.delete_prefix(dir+"/"))
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig)
      data["evidence"] << {key:,before:old,after:fresh,boot:data["boot"],origin:{rows:,edges:rows.flat_map { |r| [r[:decl],r[:scope],r.dig(:input,:decl)].compact.map { |decl| {dispatch:AlignedExit.key(decl)} } }.uniq,
        alignment:Digest::SHA256.file(aligned).hexdigest,assumes:"ordinary Rails, complete private dispatch, no reflection, external callbacks, concurrent mutation or redefinition; rebuild from inputs on any change"}}
      p [key,fresh]
    end
  end
  File.write(out+".json",JSON.generate(data))
end
