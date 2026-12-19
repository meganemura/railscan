# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"

module ExitLedger
  def self.run(args, prefix, scope: Prism::ClassNode)
    root,full,counter,prior,out = args
    require File.expand_path(counter)
    data = JSON.parse(File.read(prior))
    file = "#{full}/facts.json"
    raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
    facts = JSON.parse(File.read(file))
    base = Hash.new { |h,k| h[k] = [] }
    Dir["#{full}/sig/sigfactory/**/*.rbs"].each do |file|
      RailsFacts::Overlay.methods(File.read(file)) { |k,m| base[k] << m }
    end
    data["sources"].each do |path,sha|
      next unless path.start_with?(prefix)
      src = "#{root}/#{path}"
      raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
      tree = Prism.parse_file(src)
      raise unless tree.success?
      tree.value.statements.body.select { |n| Array(scope).any? { |kind| kind === n } }.each do |cls|
        owner = cls.constant_path.slice
        ns = facts["namespaces"].select { _1["name"] == owner }
        next unless ns.one? && Prism::StatementsNode === cls.body
        defs = cls.body.body.grep(Prism::DefNode)
        defs.each do |fn|
          type, fields, prior_result = yield(fn, cls, path, data, facts)
          next unless fields && defs.one? { _1.name == fn.name }
          key = [owner,"instance",fn.name.to_s]
          next unless ns.first["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last }
          next if data["evidence"].any? { _1["key"] == key }
          if ENV["RESEARCH_INTERFACE_EXIT"] == "1" && base[key].empty?
            inherited = [owner+"::_Record","instance",key.last]
            next unless base[inherited].one?
            path_rbs = base[inherited].first.location.buffer
            decls = RBS::Parser.parse_signature(path_rbs).last
            next unless decls.one? { |d| RBS::AST::Declarations::Class === d && d.name.to_s == "::#{owner}" &&
              d.members.grep(RBS::AST::Members::Include).one? { _1.name.to_s == "::#{inherited.first}" } }
            fields = fields.merge(declared_owner:owner, interface:inherited.first)
            key = inherited
            next if data["evidence"].any? { _1["key"] == key }
          end
          next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
          before = base[key].first.overloads.first.method_type.to_s
          prior_result ||= "untyped"
          next unless before.end_with?(" -> #{prior_result}")
          after = before.delete_suffix(prior_result)+type
          RBS::Parser.parse_method_type(after)
          origin = {path:,sha:,line:fn.location.start_line,fields:,assumes:fields.fetch(:premise)}
          data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
          p [key,after]
        end
      end
    end
    Dir.mkdir(out)
    File.write("#{out}/evidence.json",JSON.pretty_generate(data))
  end
end
