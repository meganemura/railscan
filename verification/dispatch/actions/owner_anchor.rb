require "json"
require "digest"

# Companion to owners_boot.rb (21dee5ec). Invoke in the same VM, after collection.
# Raw reflections cannot distinguish nil singleton names or stale named objects.
module OwnerAnchor
  module_function
  def current(name)
    name.split("::").reduce(Object) do |mod,part|
      return unless Module === mod && Module.instance_method(:const_defined?).bind_call(mod,part,false)
      return if Module.instance_method(:autoload?).bind_call(mod,part,false)
      Module.instance_method(:const_get).bind_call(mod,part,false)
    end
  rescue NameError,TypeError
    nil
  end

  def capture(owners)
    counts=Hash.new(0)
    ObjectSpace.each_object(Module) do |m|
      n=Module.instance_method(:name).bind_call(m)
      counts[n]+=1 if owners.key?(n)
    end
    owners.to_h do |name,info|
      mod=current(name)
      unique=counts[name]==1 && Module===mod && Module.instance_method(:name).bind_call(mod)==name
      checks={}
      if unique
        info.fetch("methods").each do |key,raw|
          singleton=key.start_with?("self.")
          target=singleton ? class << mod; self; end : mod
          selector=key.delete_prefix("self.")
          method=Module.instance_method(:instance_method).bind_call(target,selector)
          file,line=method.source_location
          visibility=%w[public private protected].find do |v|
            Module.instance_method("#{v}_instance_methods").bind_call(target,false).include?(selector.to_sym)
          end
          checks[key]={
            direct:method.owner.equal?(target), original:method.original_name.to_s,
            visibility:, line:, file:, sha:file && File.file?(file) ? Digest::SHA256.file(file).hexdigest : nil
          }
        rescue NameError,TypeError
          checks[key]={direct:false}
        end
      end
      [name,{unique:,count:counts[name],methods:checks}]
    end
  end

  def record(owners_file,facts_file,out)
    data={owners:Digest::SHA256.file(owners_file).hexdigest,boot:Digest::SHA256.file(facts_file).hexdigest,
          checks:capture(JSON.parse(File.read(owners_file))),verified:false}
    File.open(out,"wx") { _1.write(JSON.generate(data)) }
  end
end
