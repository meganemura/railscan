# frozen_string_literal: true

require "json"
require "digest"
require "prism"
require "rbs"

module RailsFacts
  # Research only. A case guard restricts one dispatch, never the reader signature.
  class BranchReturns
    include Prism
    def initialize(root,boot,ledger,groups = [])
      @groups = groups.group_by { _1.values_at("owner","name") }
      @boot = boot
      @roles = {}
      @readers = {}
      @existing = ledger["rows"].filter_map { |r| [r["owner"],r["name"]] if r["type"] }.to_h { [_1,true] }
      @queries = {}
      raise "boot required" unless ledger["mode"] == "boot"
      ledger["rows"].each do |row|
        if %w[column association].include?(row["kind"]) && row["type"] && row["observed"]
          @readers[[row["owner"],row["name"]]] = row
        end
        if row["kind"] == "column" && row["type"]
          key = [row["owner"],row["name"]+"?"]
          method = @boot.dig(key.first,"methods",key.last)
          if method && method["attribute"] && method["original"] == key.last
            @queries[key] = {column:row,method:,axiom:"ActiveRecord query_attribute"}
          end
        end
        next unless row["kind"] == "association" && row["type"] == "::ActiveRecord::Base?"
        next unless row.dig("deps",0,"reflection","macro") == "belongs_to"
        @roles[[row["owner"],row["name"]]] = row
      end
      @defs = {}
      Dir["#{root}/app/models/**/*.rb"].sort.each do |path|
        source = File.binread(path)
        sha = Digest::SHA256.hexdigest(source)
        parsed = Prism.parse(source)
        next unless parsed.success?
        parsed.value.statements.body.grep(ClassNode).each do |klass|
          owner = klass.constant_path.slice
          next unless @boot[owner] && StatementsNode === klass.body
          klass.body.body.grep(DefNode).each do |node|
            name = node.name.to_s
            fact = @boot.dig(owner,"methods",name)
            next unless fact && fact.values_at("owner","original","sha","line") == [owner,name,sha,node.location.start_line]
            next if node.receiver || !(StatementsNode === node.body) || node.body.body.empty?
            params = node.parameters
            next if params && !params.compact_child_nodes.all? { RequiredParameterNode === _1 }
            *guards,tail = node.body.body
            next unless guards.all? { literal_exit?(_1) }
            @defs[[owner,name]] = [tail,fact,guards,params&.requireds&.size || 0]
          end
        end
      end
    end

    def literal_exit?(node)
      return false unless IfNode === node || UnlessNode === node
      return false if IfNode === node ? node.subsequent : node.else_clause
      statements = node.statements&.body
      return false unless statements&.one? && ReturnNode === statements.first
      args = statements.first.arguments&.arguments
      args&.one? && (TrueNode === args.first || FalseNode === args.first)
    end

    def reader?(node,name)
      CallNode === node && !node.receiver && !node.arguments && !node.block && node.name.to_s == name
    end

    def boolean?(node,owner,guard,deps,seen)
      case node
      when TrueNode, FalseNode then true
      when AndNode, OrNode
        boolean?(node.left,owner,guard,deps,seen) && boolean?(node.right,owner,guard,deps,seen)
      when ParenthesesNode then boolean?(node.body,owner,guard,deps,seen)
      when StatementsNode
        node.body.size == 1 && boolean?(node.body.first,owner,guard,deps,seen)
      when CaseNode
        return false unless CallNode === node.predicate && node.else_clause
        name = node.predicate.name.to_s
        role = @roles[[owner,name]]
        return false unless role && reader?(node.predicate,name)
        deps << role
        node.conditions.all? do |arm|
          next false unless arm.conditions.size == 1 && ConstantReadNode === arm.conditions.first
          target = arm.conditions.first.slice
          deps << {reader:name,target:,line:arm.location.start_line}
          @boot[target] && boolean?(arm.statements,owner,[name,target],deps,seen)
        end && boolean?(node.else_clause.statements,owner,nil,deps,seen)
      when CallNode
        return false if node.safe_navigation? || node.block
        if !node.receiver || SelfNode === node.receiver
          return false if node.arguments
          key = [owner,node.name.to_s]
          if @queries[key]
            deps << @queries[key]
            return true
          end
          return prove(key,deps,seen)
        end
        if %i[! == != >= <= > < nil? present? blank?].include?(node.name)
          deps << {axiom:node.name,site:node.location.start_offset}
          return true
        end
        return false unless guard && reader?(node.receiver,guard.first) && !node.arguments
        prove([guard.last,node.name.to_s],deps,seen)
      end
    end

    def prove(key,deps,seen,nullable: false)
      body,fact,guards,arity = @defs[key]
      return false unless body && !seen.include?(key)
      return if arity.positive? && !seen.empty?
      queue = [body,*guards.map(&:predicate)]
      until queue.empty?
        node = queue.pop
        return false if [ReturnNode,YieldNode,SuperNode,ForwardingSuperNode,BlockNode,DefNode].any? { _1 === node }
        queue.concat(node.compact_child_nodes)
      end
      deps << {key:,fact:,exits:guards.map { [_1.location.start_offset,_1.statements.slice] }}
      local = []
      if boolean?(body,key.first,nil,local,seen+[key])
        deps.concat(local)
        return "bool"
      end
      # The only normal values short-circuiting && are false and nil.
      # No assumption about the truthiness of a persisted or unsaved reader.
      return unless nullable && AndNode === body
      deps << {axiom:"ruby_and_false_or_nil",left:body.left.location.start_offset}
      return "bool?" if boolean?(body.right,key.first,nil,deps,seen+[key])
    end

    def projection(owner,node,deps)
      return unless CallNode === node && !node.block
      name = node.name.to_s
      if !node.receiver || SelfNode === node.receiver
        return if node.arguments
        row = @readers[[owner,name]]
        return unless row
        deps << row
        return row["type"]
      end
      input = projection(owner,node.receiver,deps)
      return unless input
      args = node.arguments&.arguments || []
      if input == :pluck_array
        return unless name == "join" && (args.empty? || (args.one? && StringNode === args.first))
        deps << {axiom:"synchronous pluck then Array#join"}
        return "::String"
      end
      receiver = input.delete_suffix("?")
      if name == "count" && receiver.end_with?("::ActiveRecord_Associations_CollectionProxy")
        return unless args.empty? || (args.one? && (StringNode === args.first || SymbolNode === args.first))
        row = deps.last
        return unless row.is_a?(Hash) && row["kind"] == "association"
        snapshots = @groups[row.values_at("owner","name")]
        return unless snapshots&.one?
        fact = snapshots.first
        return unless fact["site"] == row["site"] && fact["target"] == row.fetch("deps").first &&
                      fact["groups"] == 0 && fact["rails"] == @boot.dig(row["owner"],"rails")
        deps << {axiom:"ungrouped CollectionProxy count",snapshot:fact}
        return node.safe_navigation? && input.end_with?("?") ? "::Integer?" : "::Integer"
      end
      result = if receiver.end_with?("::ActiveRecord_Associations_CollectionProxy") &&
                  name == "pluck" && !input.end_with?("?") && args.one? && SymbolNode === args.first
                 # Intermediate only. Do not emit an unparameterized array.
                 :pluck_array
               elsif receiver == "::String" && name == "to_s" && args.empty?
                 "::String"
               elsif args.empty?
                 row = @readers[[receiver.delete_prefix("::"),name]]
                 return unless row
                 deps << row
                 row["type"]
               end
      return unless result
      deps << {call:name,input:,safe:node.safe_navigation?}
      return result if result == :pluck_array
      node.safe_navigation? && input.end_with?("?") && !result.end_with?("?") ? "(#{result})?" : result
    end

    def run
      @defs.keys.sort.filter_map do |key|
        next if @existing[key]
        deps = []
        type = prove(key,deps,[],nullable:true)
        body,fact,guards,arity = @defs[key]
        if !type && guards.empty? && arity.zero?
          deps = [{key:,fact:}]
          type = projection(key.first,body,deps)
        end
        next unless String === type
        {key:,arity:@defs[key].last,deps:,verified:false,assumes:"standard Boolean comparisons on scalar operands, Ruby Boolean operators and ActiveSupport predicates, stable reader and target lookup, ordinary class guards and normal exits",type:}
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,boot,dir,snapshot = ARGV
  groups = snapshot ? JSON.parse(File.read(snapshot)) : []
  rows = RailsFacts::BranchReturns.new(root,JSON.parse(File.read(boot)),JSON.parse(File.read("#{dir}/ledger.json")),groups).run
  source = rows.select { _1[:arity].zero? }.group_by { _1[:key].first }.map do |owner,group|
    "class #{owner}\n" + group.map { "  def #{_1[:key].last}: () -> #{_1[:type]}\n" }.join + "end\n"
  end.join
  RBS::Parser.parse_signature(source)
  File.write("#{dir}/branches.json",JSON.pretty_generate(rows))
  File.write("#{dir}/branches.rbs",source)
  p rows.map { _1[:key] }
end
