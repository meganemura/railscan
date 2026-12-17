# frozen_string_literal: true

require "json"
require "rbs"
require "fileutils"
require "digest"

module RailsFacts
  module GenericOverlay
    module_function

    def adapt(files,product)
      name = product.fetch("owner")
      fields = product.fetch("fields")
      refs = /(?<!\w)#{Regexp.escape(name.split("::").last)}(?!\w)/
      return unless files.values.sum { _1.scan(refs).size } == 1
      path,source = files.find { |_,s| refs.match?(s) }
      decls = RBS::Parser.parse_signature(source).last
      return unless decls.one?
      decl = decls.first
      return unless RBS::AST::Declarations::Class === decl && decl.type_params.empty? &&
        decl.name.to_s == "::#{name}" && decl.super_class&.name&.to_s == "::Data"
      template = RBS::Parser.parse_signature(product.fetch("rbs")).last.first
      return unless template.name == decl.name && template.type_params.size == fields.size
      params = template.type_params.map { _1.name.to_s }
      return if params.any? { source.match?(/\b#{_1}\b/) }
      pos = decl.location[:name].end_pos
      edits = [[pos,pos,"[#{params.join(', ')}]"]]
      members = decl.members.grep(RBS::AST::Members::MethodDefinition)
      template.members.each do |candidate|
        matches = members.select { _1.kind == candidate.kind && _1.name == candidate.name }
        return unless matches.one?
        old = matches.first
        return if old.overloading? || old.annotations.any?
        return unless old.overloads.size == candidate.overloads.size
        old.overloads.zip(candidate.overloads).each do |left,right|
          prior = left.method_type
          after = right.method_type
          return unless prior.type_params.empty? && prior.block && !prior.block.required
          return unless prior.to_s.include?("?{ (?) -> untyped }")
          expected = after.type.param_to_s.gsub(/\bField\d+\b/,"untyped")
          return unless prior.type.param_to_s == expected
          return unless prior.type.return_type.to_s == (old.kind == :instance ? "untyped" : "instance")
          loc = prior.location
          replacement = after.to_s.sub(" -> ", " ?{ (?) -> untyped } -> ")
          edits << [loc.start_pos,loc.end_pos,replacement]
        end
      end
      result = source.dup
      edits.sort.reverse_each { |a,b,text| result[a...b] = text }
      RBS::Parser.parse_signature(result)
      [path,result]
    end

    def run(root,derived,dest)
      raise if File.exist?(dest)
      files = Dir["**/*.rbs",base:root].to_h { |p| [p,File.read(File.join(root,p))] }
      FileUtils.mkdir_p(dest)
      rows = JSON.parse(File.read("#{derived}/products.json")).map do |product|
        row = {owner:product["owner"], verified:false, deps:product["deps"], site:product["site"], status:"held"}
        next row unless product["rbs"] && (change = adapt(files,product))
        path,result = change
        file = File.join(dest,"conditional",path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file,result)
        row.merge(status:"conditional",path:,sha:Digest::SHA256.hexdigest(files[path]),
                  assumes:"no external references to the old type arity, standard Data creation")
      end
      File.write("#{dest}/comparison.json",JSON.pretty_generate(rows))
      p rows.map { _1[:status] }.tally
    end
  end
end

RailsFacts::GenericOverlay.run(*ARGV) if $PROGRAM_NAME == __FILE__
