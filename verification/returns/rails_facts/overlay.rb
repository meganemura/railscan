# frozen_string_literal: true

require "rbs"
require "json"
require "digest"
require "fileutils"
require_relative "json_values"

module RailsFacts
  module Overlay
    module_function

    def methods(source)
      RBS::Parser.parse_signature(source).last.each do |decl|
        next unless decl.respond_to?(:members)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |member|
          key = [decl.name.to_s.delete_prefix("::"),member.kind.to_s,member.name.to_s]
          yield key,member
        end
      end
    end

    def run(root,derived,dest)
      raise if File.exist?(dest)
      scopes = {}
      if ENV["SCOPE_INPUTS"] == "1"
        ledger = JSON.parse(File.read("#{derived}/ledger.json"))
        raise "requires boot evidence" unless ledger["mode"] == "boot"
        ledger["rows"].each do |row|
          next unless row["kind"] == "scope" && row["type"] && row.dig("observed","file") == "active_record/scoping/named.rb"
          scopes[[row["owner"],"singleton",row["name"].delete_prefix("self.")]] = row
        end
      end
      proposals = {}
      signatures = {}
      Dir["#{derived}/*.rbs"].sort.each do |file|
        methods(File.read(file)) do |key,m|
          raise "collision #{key}" if proposals.key?(key)
          signatures[key] = m
          proposals[key] = {source:File.basename(file), key:, proposed:m.overloads.first.method_type.type.return_type.to_s}
        end
      end
      partial = File.join(derived,"branches.json")
      if File.file?(partial)
        JSON.parse(File.read(partial)).each do |entry|
          arity = entry.fetch("arity",0)
          next if arity.zero?
          owner,name = entry.fetch("key")
          key = [owner,"instance",name]
          raise "invalid branch" unless arity.positive? && %w[bool bool?].include?(entry["type"]) && entry["verified"] == false
          raise "collision #{key}" if proposals.key?(key)
          proposals[key] = {source:"branches.json",key:,arity:,proposed:entry["type"]}
        end
      end
      found = Hash.new { |h,k| h[k] = [] }
      files = {}
      Dir["**/*.rbs",base:root].sort.each do |path|
        source = File.read(File.join(root,path))
        methods(source) do |key,m|
          next unless proposals.key?(key)
          files[path] = source
          found[key] << [path,m]
        end
      end
      held = ENV["WITHDRAW"] ? JSON.parse(File.read(ENV.fetch("WITHDRAW"))).fetch("held") : []
      changes = Hash.new { |h,k| h[k] = [] }
      proposals.each do |key,row|
        if held.include?(key)
          row[:status] = :withdrawn
          next
        end
        matches = found[key]
        row[:status] = matches.empty? ? :absent : :ambiguous
        next unless matches.one?
        path,m = matches.first
        row.merge!(path:,line:m.location.start_line,sha:Digest::SHA256.hexdigest(files[path]),status: :overloaded)
        if row[:source] == "products.rbs"
          row[:status] = :requires_generics
          next
        end
        next unless m.overloads.one? && !m.overloading?
        type = m.overloads.first.method_type.type.return_type
        old = type.to_s
        row[:previous] = old
        row[:status] = if old == row[:proposed]
                         :same
                       elsif old == "untyped"
                         :return
                       elsif old == "::Hash[untyped, untyped]" && row[:proposed].start_with?("::Hash[")
                         :elements
                       else
                         :different
                       end
        if row[:status] == :same && scopes.key?(key)
          old_method = m.overloads.first.method_type
          candidate = signatures[key].overloads.first.method_type
          if old_method.type.param_to_s == "*untyped, **untyped" && !old_method.block &&
              old_method.type_params.empty? && !candidate.block && !candidate.to_s.include?("untyped")
            domain = scopes.fetch(key).fetch("deps").last
            loc = old_method.location
            row.merge!(status:domain.empty? ? :scope_arity : :scope_inputs,params:domain.size,
                       site:scopes[key]["site"],proposed:candidate.to_s,previous:old_method.to_s)
            changes[path] << [loc.start_pos,loc.end_pos,candidate.to_s]
          end
        end
        next unless %i[return elements].include?(row[:status])
        if row[:source] == "store_writers.rbs"
          prior = m.overloads.first.method_type
          candidate = signatures[key].overloads.first.method_type
          row[:status] = :argument_mismatch
          next unless prior.to_s == "(untyped) -> untyped" &&
            candidate.to_s == "[Value] (Value) -> Value?" && key.last.end_with?("=")
          loc = prior.location
          row.merge!(status: :generic_writer,proposed:candidate.to_s,previous:prior.to_s)
          changes[path] << [loc.start_pos,loc.end_pos,candidate.to_s]
          next
        end
        fn = m.overloads.first.method_type.type
        if row[:source] == "branches.json"
          unless fn.is_a?(RBS::Types::Function) && fn.required_positionals.size == row[:arity] &&
              fn.optional_positionals.empty? && fn.trailing_positionals.empty? && !fn.rest_positionals &&
              fn.required_keywords.empty? && fn.optional_keywords.empty? && !fn.rest_keywords
            row[:status] = :argument_mismatch
            next
          end
        elsif fn.param_to_s != signatures[key].overloads.first.method_type.type.param_to_s
          row[:status] = :argument_mismatch
          next
        end
        loc = type.location
        raise unless files[path][loc.start_pos...loc.end_pos] == loc.source
        changes[path] << [loc.start_pos,loc.end_pos,row[:proposed]]
      end
      FileUtils.mkdir_p(dest)
      if changes.values.flatten.include?(JsonValues::NAME + "?")
        raise "existing JSON alias" if Dir["**/*.rbs",base:root].any? { File.read(File.join(root,_1)).include?("sigfactory_json_value") }
        raise "alias file collision" if File.exist?(File.join(root,"json_value.rbs"))
        FileUtils.mkdir_p("#{dest}/conditional")
        File.write("#{dest}/conditional/json_value.rbs",JsonValues::DECLARATION)
      end
      changes.each do |path,edits|
        text = files[path].dup
        edits.sort.reverse_each { |a,b,t| text[a...b] = t }
        RBS::Parser.parse_signature(text)
        file = File.join(dest,"conditional",path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file,text)
      end
      File.write("#{dest}/comparison.json",JSON.pretty_generate({verified:false,rows:proposals.values}))
      p [dest,proposals.values.map { _1[:status] }.tally]
    end
  end
end

RailsFacts::Overlay.run(*ARGV) if $PROGRAM_NAME == __FILE__
