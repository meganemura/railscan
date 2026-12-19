require_relative "exits"
require "fileutils"

class Delivery < Exits
  def initialize(facts,controller,helpers,off)
    super(helpers:,off:)
    @models=facts["models"].to_h { [_1["name"],_1] }
    @parents=facts["namespaces"].to_h { [_1["name"],_1["superclass"]] }
    @controller=controller
  end

  def typed(n,key,*types)
    return value(n,nil) if @off.include?(key)
    inspect_nested(n)
    @trace << [key,n.location.start_offset,n.slice]
    types.flat_map { value(n,_1,[key.to_s]) }
  end

  def visit(n)
    if Prism::InstanceVariableOrWriteNode === n && n.value.slice=="request.referer"
      return typed(n,:fresh_request,"::String","nil")
    end
    if Prism::CallNode === n && !n.safe_navigation?
      if !n.receiver && !n.block && n.arguments && !@controller["defined"].key?(n.name.to_s)
        return typed(n,:send_file,"::_StreamedFile") if n.name==:send_file
        return typed(n,:send_data,"::String") if n.name==:send_data
      end
      if n.receiver&.slice=="Rails.cache" && n.name==:delete && !n.block
        return typed(n,:cache_delete,"false","true")
      end
      if n.name==:transaction && Prism::ConstantReadNode === n.receiver && @models[n.receiver.slice] &&
          Prism::BlockNode === n.block && !n.arguments && n.block.body.body.one?
        branch=n.block.body.body.first
        if Prism::IfNode === branch && Prism::ElseNode === branch.subsequent &&
            branch.subsequent.statements.slice=="raise ActiveRecord::Rollback"
          job=branch.statements.body.last
          if Prism::CallNode === job && job.name==:perform_later && Prism::ConstantReadNode === job.receiver && !job.block &&
              !job.safe_navigation? && !n.block.breadth_first_search { |x| Prism::BreakNode === x || Prism::NextNode === x }
            klass=job.receiver.slice
            chain=[klass]
            while @parents[chain.last] && !chain.include?(@parents[chain.last])
              chain << @parents[chain.last]
            end
            if chain.last=="ActiveJob::Base"
              @trace << [:enqueue,chain,"job object does not imply successful enqueue"]
              return typed(n,:transaction,"::#{klass}","false","nil")
            end
          end
        end
      end
    end
    super
  end
end

if __FILE__==$0
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  FileUtils.cp_r(prior,dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  rows=JSON.parse(File.read(prefix+".json"))
  controllers=facts["controllers"].to_h { [_1["name"],_1] }
  added=rows.filter_map do |r|
    next unless r["old"]=="untyped" && r["match"] && r["hosts"]==[r["owner"]]
    file=r["file"]
    path="#{dest}/#{file}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{file}")
    pattern=/^(  def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    node=Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset==r["byte"] }
    c=controllers.fetch(r["owner"])
    next unless c["actions"].include?(r["name"]) && !node.parameters
    helpers={}
    text.scan(/^  (?:private )?def (\w+[!?]?): \(\) .* -> \(?::String\)?$/).flatten.each do |name|
      entry=rows.find { _1["owner"]==r["owner"] && _1["name"]==name }
      next unless entry && entry["match"] && entry["hosts"].include?(r["owner"])
      helpers[name.to_sym]={id:"#{r["owner"]}##{name}@#{entry["sha"]}:#{entry["byte"]}",types:["::String"]}
    end
    run=->(off) { Delivery.new(facts,c,helpers,off).result(node) }
    plan=run.call([])
    next unless plan[:type]
    off=%i[fresh_request send_file send_data cache_delete transaction].select { !run.call([_1])[:type] }
    next if off.empty? || off.map(&:to_s).include?(ENV["WITHOUT_RULE"])
    type=plan[:type]
    type="bool" if type=="false | true"
    type="(#{type})" if type.include?(" | ")
    text.sub!(pattern) { "#{$1}#{type}" }
    text << "\ninterface _StreamedFile\n  def body: () -> ::String\nend\n" if type.include?("::_StreamedFile")
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("path","sha","byte","owner","name").merge(plan:,off:,type:)
  end
  p added.map { [_1["owner"],_1["name"],_1[:type],_1[:off]] }
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumes:["standard Rails dispatch and callbacks; fresh controller without earlier referer writes",
      "Rack referer string or absent, ordinary rendered binary data, local file body, boolean cache deletion",
      "ordinary transaction commit value or rollback nil; enqueue returns job or false; no effect success inferred"]}))
end
