# frozen_string_literal: true
require "rbs"
require "json"
require "digest"
require "pathname"

module EffectiveSlots
  module_function
  def slot(func,key)
    case key
    when "return" then func.return_type
    when "*" then func.rest_positionals&.type
    when "**" then func.rest_keywords&.type
    else
      param = (func.required_positionals+func.optional_positionals+func.trailing_positionals).find { _1.name.to_s==key }
      (param || func.required_keywords[key.to_sym] || func.optional_keywords[key.to_sym])&.type
    end
  end

  def classify(defs,key)
    rows = defs.map do |d|
      loc = d.member.location
      {declared:d.defined_in.to_s,line:loc.start_line,sha:Digest::SHA256.hexdigest(loc.buffer.content),
        signature:d.type.to_s,type:slot(d.type.type,key)&.to_s}
    end
    values = rows.map { _1[:type] }.uniq
    status = if rows.empty? || values.include?(nil)
      "missing"
    elsif values.any? { _1.match?(/\b(?:untyped|void)\b/) }
      "unresolved"
    elsif values.one?
      "candidate"
    else
      "overloads"
    end
    {status:,rows:}
  end
end

if $PROGRAM_NAME==__FILE__
  input,root,out = ARGV
  data = JSON.parse(File.read(input))
  loader = RBS::EnvironmentLoader.new
  libs = File.readlines(File.join(root,"Steepfile")).grep(/^  library /).flat_map { _1.scan(/"([^"]+)"/).flatten }
  libs.each { loader.add(library:_1) }
  loader.add(path:Pathname(File.join(root,"sig")))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  results = data["remaining"].filter_map do |o,s,n,k,r|
    next unless r=="absent"
    name = RBS::TypeName.parse(o)
    begin
      definition = s ? builder.build_singleton(name) : builder.build_instance(name)
      answer = EffectiveSlots.classify(definition.methods[n.to_sym]&.defs || [],k)
    rescue RBS::BaseError => e
      answer = {status:"error",error:e.class.to_s,message:e.message[0,240]}
    end
    answer.merge(key:[o,s,n,k])
  end
  p results.map { _1[:status] }.tally
  p results.select { _1[:status]=="candidate" }.map { |r| [r[:key][2],r[:rows].first[:type]] }
  File.write(out,JSON.generate({boot:data["boot"],summary:data["summary"],libs:,results:,
    policy:"Effective signatures are evidence only. Keep all original slots, do not duplicate inherited declarations or count anonymous parameters twice."}))
end
