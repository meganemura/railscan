load File.join(__dir__,"pages161.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
report=JSON.parse(File.read("#{root}/page162.json"))
proof={}
{
  "active_support/rescuable"=>["rescue_from","::ActiveSupport::Rescuable::ClassMethods",8,%w[handler_registration class_arguments array_each]],
  "active_model/attribute_registration"=>["attribute","::ActiveModel::AttributeRegistration::ClassMethods",11,%w[registration ar_reset timestamp_super attributes_super inheritance_super recursive_schema class_subclasses array_each]]
}.each do |path,(name,owner,count,deps)|
  rows=report["files"].flat_map do |file|
    Array(file["calls"]).filter_map do |c|
      next unless Array(c["method_decls"]).include?("#{owner}##{name}")
      raise unless c["method_decls"]==["#{owner}##{name}"]
      if name=="rescue_from"
        raise unless c["arguments"].all?{|a|a["type"].start_with?("singleton(")} && c["keyword_splats"]==[]
      else
        raise unless file["path"].start_with?("app/models/")
      end
      [file["path"],Digest::SHA256.file("#{root}/#{file["path"]}").hexdigest,c["start"],c["self_type"],c["arguments"]]
    end
  end
  raise unless rows.size==count
  base=File.read("tmp/pre160/#{File.basename(path)}.rbs")
  active=!held.intersect?(deps)
  body=base.sub(/^(  def #{name}: .* -> )untyped$/){$1+"::Array[::Class]"}
  raise if body==base
  File.write("#{root}/sig/sigfactory/#{path}/class_methods.rbs",active ? body : base)
  proof[name]={rows:,owner:,deps:,active:,result:"Array[Class]",base:Digest::SHA256.hexdigest(base)}
end
File.write("#{root}/dsl163-proof.json",JSON.pretty_generate(proof))
