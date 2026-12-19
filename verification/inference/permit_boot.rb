# frozen_string_literal: true
# Optional sidecar after the existing reflection runner. Never trigger
# autoload, instantiate a model, invoke a controller or inspect user data.
require "digest"
require "json"

module PermitBoot
  module_function

  def loaded(name)
    name.split("::").reduce(Object) do |owner,key|
      return unless Module === owner && !owner.autoload?(key,false) && owner.const_defined?(key,false)
      owner.const_get(key,false)
    end
  end

  def witness(klass,name,root)
    return unless Module === klass
    method = Module.instance_method(:instance_method).bind_call(klass,name)
    file,line = method.source_location
    location = if file && File.file?(file)
      absolute = File.realpath(file)
      local = absolute.start_with?("#{root}/")
      {file:local ? absolute.delete_prefix("#{root}/") : File.basename(file),
       local:,line:,sha:Digest::SHA256.file(absolute).hexdigest}
    end
    {owner:method.owner.name,original:method.original_name,location:}
  rescue NameError
    nil
  end

  def capture(model,controller,helper,fields,raw)
    root = File.realpath(Dir.pwd)
    klass = loaded(model)
    client = loaded(controller)
    params = loaded("ActionController::Parameters")
    table = loaded("ActionController::Parameters::PERMITTED_SCALAR_TYPES")
    targets = {
      "#{model}.new"=>witness(klass&.singleton_class,:new,root),
      "#{model}#initialize"=>witness(klass,:initialize,root),
      "#{controller}##{helper}"=>witness(client,helper,root),
      "#{controller}#params"=>witness(client,:params,root),
      "ActionController::Parameters#permit"=>witness(params,:permit,root),
      "ActionController::Parameters#[]"=>witness(params,:[],root)
    }
    fields.each do |field|
      [field,"#{field}="].each { |name| targets["#{model}##{name}"] = witness(klass,name,root) }
    end
    {status:"open",pid:Process.pid,raw:Digest::SHA256.file(raw).hexdigest,targets:,
     scalars:(table.map(&:name) if Array === table && table.all? { Module === _1 }),
     requires:"exact site dispatch, stable methods and complete writer and constructor census"}
  end
end

if ENV["BRIDGE_PERMIT"] && ENV["BRIDGE_LOCATIONS"]
  model,controller,helper,*fields = ENV.fetch("BRIDGE_PERMIT").split(",")
  out = PermitBoot.capture(model,controller,helper,fields,ENV.fetch("BRIDGE_FACTS"))
  file = ENV.fetch("BRIDGE_LOCATIONS") + ".permit"
  File.open(file,"wx") { _1.puts JSON.generate(out) }
end
