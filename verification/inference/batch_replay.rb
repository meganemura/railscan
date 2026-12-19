# frozen_string_literal: true
require_relative "batch_schema"

# Sparse same-run exports. Never fill missing columns from the schema.
module BatchReplay
  module_function

  def check(source,schema,table,model,boot,rows,run_boot)
    return unless boot&.match?(/\A[0-9a-f]{64}\z/) && boot == run_boot
    return unless model.fetch("table") == table
    cols = BatchSchema.columns(schema,table) or return
    parsed = Prism.parse(source)
    return unless parsed.success?
    owners = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.name.to_s == model["name"] }
    return if owners.empty?
    functions = owners.flat_map { _1.body.body.grep(Prism::DefNode) }.select(&:receiver)
    functions.filter_map do |fn|
      next unless BatchFold.shape(fn,model.fetch("name"))
      schema_fact = BatchSchema.hypothesis(fn,model.fetch("name"),cols)
      problems = []
      problems << :multiple_definitions unless functions.count { _1.name == fn.name } == 1
      if schema_fact
        schema_fact[:dependencies].each do |_,_,name,col|
          problems << [:implicit_id,name] if col[:implicit] && model["primary_key"] != name
          attrs = model.fetch("attributes").select { _1["name"] == name }
          unless attrs.one?
            problems << [:reader_count,name,attrs.size]
            next
          end
          attr = attrs.first
          problems << [:nullable,name] unless attr["null"] == col[:type].end_with?("?")
          problems << [:reader,name,attr["reads"]] unless [col[:type],col[:type].delete_suffix("?")].include?(attr["reads"])
        end
      else
        problems << :no_schema_witness
      end
      proof = BatchFold.derive(fn,model,rows,boot)
      problems << :missing_fold_or_dispatch unless proof
      problems << :different_result if proof && proof[:result] != schema_fact&.dig(:result)
      {name:fn.name,line:fn.location.start_line,boot:,source:Digest::SHA256.hexdigest(source),
       schema:Digest::SHA256.hexdigest(schema),table:,schema_fact:,problems:,verified:false,
       conditional:problems.empty? ? proof : nil}
    end
  end
end
