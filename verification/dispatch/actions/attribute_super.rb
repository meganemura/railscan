require_relative "association_guard"

module AttributeSuper
  module_function
  def match(fn)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode===fn.body && fn.body.body.size==1
    c=fn.body.body.first
    return unless Prism::CallNode===c && c.safe_navigation? && c.name==:html_safe && !c.arguments && !c.block
    return if !(Prism::ForwardingSuperNode===c.receiver) || c.receiver.block
    c
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  facts=JSON.parse(File.read(boot))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=[]
  facts.fetch("models").each do |m|
    path=m["path"]
    next unless path && facts.dig("inputs","files",path)
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise path unless sha==facts.dig("inputs","files",path)
    tree=Prism.parse(src)
    raise path unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
      next unless cl.constant_path.slice==m["name"] && cl.body
      cl.body.body.grep(Prism::DefNode).each do |fn|
        call=AttributeSuper.match(fn)
        next unless call
        key=["::"+m["name"],false,fn.name.to_s]
        next unless table[key] && !table[key]["result"]
        cols=m["attributes"].select { _1["name"]==key.last }
        next unless cols.size==1 && cols.first["reads"]=="::String"
        ids=["super:"+key.first+"#"+key.last,"attribute:"+m["table"]+"."+key.last,"String#html_safe"]
        plans << {key:,path:,sha:,ids:,span:AssociationGuard.span(call),attribute:cols.first,
          candidate:"generated attribute reader",hold:"ancestor suffix not captured",active:(ids & ENV.fetch("REVOKE","").split(",")).empty?}
      end
    end
  end
  edits=plans.select { _1[:active] }.map { [_1[:key],nil,"::String?"] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,
    methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["super reaches generated reader with no intervening module, stable descendants and lookup",
      "ordinary text attribute including unsaved nil, String#html_safe returns a String subtype"]}))
  p edits
end
