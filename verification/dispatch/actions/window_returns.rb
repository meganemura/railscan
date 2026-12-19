require_relative "cache_store_paths"

module WindowReturns
  extend self
  def tokens(src)
    Prism.lex(src).value.filter_map { |n,_| n.value unless [:NEWLINE,:IGNORED_NEWLINE,:EOF].include?(n.type) }
  end

  def identity?(fn)
    return false unless fn && fn.parameters&.requireds&.one? && Prism::StatementsNode===fn.body
    name=fn.parameters.requireds.first.name
    local=->(n) { Prism::LocalVariableReadNode===n && n.name==name }
    return false unless local.call(fn.body.body.last)
    return false if AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).any? { _1.name==name }
    fn.body.body[0...-1].all? do |n|
      if Prism::IfNode===n && !n.subsequent && n.statements.body.one? && Prism::ReturnNode===n.statements.body.first
        args=n.statements.body.first.arguments&.arguments
        args&.one? && (local.call(args.first) || (Prism::NilNode===args.first && AssociationGuard.call(n.predicate,:nil?) && local.call(n.predicate.receiver)))
      else
        Prism::CallOrWriteNode===n && local.call(n.receiver) && AssociationGuard.nodes(n,Prism::ReturnNode).empty?
      end
    end
  end

  def analyze(outer,inner,route)
    methods=inner.body.body.grep(Prism::DefNode).reject(&:receiver).to_h { [_1.name,_1] }
    host=outer.body.body.grep(Prism::DefNode).reject(&:receiver).to_h { [_1.name,_1] }
    init=methods.fetch(:initialize)
    x,y,z=init.body.body.map(&:name)
    each=methods.fetch(:each)
    loop_call=CachePaths.tail(each)
    return unless Prism::CallNode===loop_call && Prism::BlockNode===loop_call.block
    i=loop_call.block.parameters.parameters.requireds.first.name
    return unless tokens(loop_call.slice)==tokens("#{z}.times do |#{i}| yield self[#{i}] end")
    lookup=methods.fetch(:[])
    p=lookup.parameters.requireds.first.name
    expected=<<~RUBY_BODY
      #{p} += #{z} if #{p}.negative?
      return nil unless #{p}.between?(0, #{z} - 1)
      #{x}[#{y} + #{p}]
    RUBY_BODY
    return unless tokens(lookup.body.slice)==tokens(expected)
    outer_index=host.fetch(:[])
    arg=outer_index.parameters.requireds.first.name
    call=CachePaths.tail(outer_index)
    return unless call && Prism::CallNode===call && !call.receiver && identity?(host[call.name])
    return unless tokens(call.slice)==tokens("#{call.name}(#{route["slot"]}[#{arg}])")
    evidence=[init,each,lookup,outer_index,host[call.name]]
    wrappers=[:first,:last].filter_map do |name|
      n=methods[name]
      next unless n && tokens(n.body.slice)==tokens("self[#{name==:first ? 0 : -1}]")
      evidence << n
      name.to_s
    end
    {spans:evidence.map { |f| [f.name,AssociationGuard.span(f)] },wrappers:,index:p.to_s,
      chain:[x,outer_index.name,route["slot"],call.name],yield_site:AssociationGuard.span(loop_call.block.body.body.first)}
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,proof,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  win=JSON.parse(File.read(proof))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==win["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=[]
  win["plans"].map { _1["route"] }.uniq.each do |route|
    path,sha=route["entry"]["site"]
    source=File.read("#{root}/#{path}")
    raise unless sha==Digest::SHA256.hexdigest(source)
    owner=route["entry"]["original"]
    row=route["query"].first+"?"
    init=[owner,false,"initialize"]
    inputs=win["plans"].select { _1["change"].first==init && win["changes"].include?(_1["change"]) }
    next unless inputs.size==3
    deps=inputs.flat_map { _1["ids"] }.uniq+["stable_ivars","Integer#times"]
    ast=Prism.parse(source)
    raise unless ast.success?
    ast.value.statements.body.grep(Prism::ClassNode).each do |outer|
      next unless Prism::StatementsNode===outer.body
      outer.body.body.grep(Prism::ClassNode).each do |inner|
        next unless owner=="::"+outer.constant_path.slice+"::"+inner.constant_path.slice
        evidence=WindowReturns.analyze(outer,inner,route)
        next unless evidence
        plans << {change:[[owner,false,"each"],nil,"::Integer"],ids:deps,route:,evidence:}
        access=deps-["Integer#times"]+["integer_index","projected_receiver","identity_return"]
        plans << {change:[[owner,false,"[]"],evidence[:index],"::Integer"],ids:access,route:,evidence:}
        ["[]",*evidence[:wrappers]].each do |m|
          plans << {change:[[owner,false,m],nil,row],ids:access,route:,evidence:,yield_type:row}
        end
      end
    end
  end
  changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
  p changes
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,changes)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
    inputs:[index,proof].map { Digest::SHA256.file(_1).hexdigest },
    assumptions:["closed creation and integer index callers, unchanged storage of projected rows or nil",
      "ordinary nil? and element indexing, stable reader and helper dispatch, no argument rebinding",
      "normal completion of Integer#times; break is a separate caller exit, no block on positive size raises"]}))
end
