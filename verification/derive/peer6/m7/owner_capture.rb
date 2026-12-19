# Optional after-boot audit. No model instantiation, query, or constant lookup.
require "json"
require "digest"

module OwnerCapture
  module_function
  def index(names)
    get=Module.instance_method(:name)
    table={}
    ObjectSpace.each_object(Module) do |mod|
      name=get.bind_call(mod)
      next unless names.include?(name)
      table[name]=table.key?(name) ? nil : mod
    end
    table
  end

  def inspect_one(row,table,root)
    owner,field,arity,path,sha,line,generated=row
    klass=table[owner]
    return "absent-or-ambiguous" unless Class===klass
    return "hidden-or-missing" unless Module.instance_method(:public_method_defined?).bind_call(klass,field)
    ref=Module.instance_method(:public_instance_method).bind_call(klass,field)
    expected=generated ? table["#{owner}::GeneratedAttributeMethods"] : klass
    return "owner" unless expected && ref.owner.equal?(expected)
    return "signature" unless ref.original_name.to_s==field && ref.arity==arity
    file=File.join(root,path)
    return "source" unless Digest::SHA256.file(file).hexdigest==sha
    if generated
      # No proof of macro linkage from this observation.
      "generated-shape"
    else
      file2,pos=ref.source_location
      file2 && pos==line && File.expand_path(file2)==File.expand_path(file) ? "site" : "location"
    end
  rescue StandardError, ScriptError
    "unknown"
  end

  def capture(rows,root)
    table=index(rows.flat_map{|o,*|[o,"#{o}::GeneratedAttributeMethods"]}.uniq)
    rows.map{|row|inspect_one(row,table,root)}
  end

  def run(plan,root)
    raw=File.binread(plan)
    sha=Digest::SHA256.hexdigest(raw)
    raise "plan drift" unless sha=="bf2c97038b73f53d4c397049fd8a4d01ee10ab1098c15a36361fd60b9126dac9"
    rows=JSON.parse(raw)
    raise unless rows.size==57 && rows.map{|r|r.first(2)}.uniq.size==57
    obs=capture(rows,root)
    {plan:sha,tally:obs.tally,status:obs}
  end
end
