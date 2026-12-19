# Standard library only. The caller supplies the already loaded constants.
require "digest"
module LookupSnapshot
  module_function

  def identify(owner, name)
    ref = Module.instance_method(:public_instance_method).bind_call(owner,name)
    return unless ref.owner.equal?(owner)
    file,line = ref.source_location
    return unless file && File.file?(file)
    origin = [Module.instance_method(:name).bind_call(owner),name.to_s,
              ref.original_name.to_s,Digest::SHA256.file(file).hexdigest,line]
    [ref,origin]
  rescue NameError, SystemCallError
    nil
  end

  def compare(klass, name, ref, origin)
    return "unknown" unless klass && ref && origin
    return "private" unless Module.instance_method(:public_method_defined?).bind_call(klass,name)
    current = Module.instance_method(:instance_method).bind_call(klass,name)
    return "override" unless current.owner.equal?(ref.owner) && current==ref
    return "stale" unless identify(ref.owner,name)==[ref,origin]
    "match"
  rescue NameError
    "unknown"
  end
end
