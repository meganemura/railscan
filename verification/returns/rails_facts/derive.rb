# frozen_string_literal: true

require_relative "catalog"
require_relative "json_values"
require_relative "inputs"
require_relative "products"
require_relative "product_use"
require_relative "grouped_readers"
require_relative "collections"
require_relative "controller_counts"
require_relative "outcomes"
require_relative "delegated"
require_relative "store"
require_relative "store_writers"
require_relative "overrides"
require_relative "enums"
require_relative "relation_methods"
require_relative "query"
require_relative "concern"
require_relative "scope_inputs"
require_relative "associations"
require "rbs"
require "fileutils"

module RailsFacts
  class Derive
    include JsonValues
    BUILTINS = %w[ActiveModel::Type::String ActiveRecord::Type::Text ActiveRecord::Type::Date
      ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter ActiveModel::Type::Boolean
      ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer ActiveModel::Type::Integer
      ActiveModel::Type::Float ActiveModel::Type::Decimal ActiveRecord::Type::DateTime
      ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Integer].freeze
    attr_reader :inputs, :db, :rows, :columns, :edges, :query, :signatures, :boot
    def initialize(root, boot = {}, paths = [], disabled = [])
      @db = Catalog.new(root)
      @boot = boot
      @rows, @columns, @edges, @signatures = [], {}, {}, {}
      @inputs = Inputs.new(db,boot,paths,disabled)
      @controllers = ControllerCounts.new(self,paths,disabled)
      @enums = Enums.new(db,boot,disabled)
      @query = Query.new(db,edges,@inputs)
    end

    def add(owner, name, kind, site, type, reason, deps = [])
      key = [owner,name]
      reason ||= :override if db.models.fetch(owner)[:defs].include?(name)
      reason = :collision if signatures.key?(key)
      reason = :invalid_name unless name.match?(/\A(self\.)?[a-z_]\w*[!?]?\z/i)
      if boot.any?
        observed = boot.dig(owner,"methods",name)
        reason = :not_observed unless observed
        reason ||= :boot_owner if kind == :association && observed && observed["association"] == false
        if kind == :column && observed && observed["attribute"] == false
          reason ||= :boot_owner unless observed["owner"] == "ActiveRecord::AttributeMethods::PrimaryKey" && name == "id"
        end
      end
      reason ||= :unknown unless type
      signatures[key] = type unless reason
      rows << {owner:, name:, kind:, site:, candidate: type, type: reason ? nil : type, reason:, deps:, observed: boot.dig(owner,"methods",name)}
    end

    def string_normalizer(owner,m,key)
      deps = ["normalizes","#{owner}.#{key}"]
      return if (@inputs.disabled & deps).any?
      sites = m[:body].grep(Prism::CallNode).select do |node|
        node.name == :normalizes && !node.receiver && db.literal(node.arguments&.arguments&.first) == key
      end
      return unless sites.one?
      call = sites.first
      options = call.arguments.arguments.last
      return unless Prism::KeywordHashNode === options
      pair = options.elements.find { Prism::AssocNode === _1 && db.literal(_1.key) == "with" }
      fn = pair&.value
      return unless Prism::LambdaNode === fn && Prism::StatementsNode === fn.body && fn.body.body.one?
      expr = fn.body.body.first
      chain = []
      while Prism::CallNode === expr && expr.receiver && !expr.block
        return if expr.arguments && !(expr.name == :first && expr.arguments.arguments.one?)
        chain.unshift(expr.name)
        expr = expr.receiver
      end
      return unless [[:to_s],[:first,:strip,:presence]].include?(chain)
      return unless expr.type == :it_local_variable_read_node ||
        (Prism::LocalVariableReadNode === expr && fn.parameters&.slice == "(#{expr.name})")
      {site: db.site(m[:site][:path],call), deps:, chain:, assumes: "String cast before normalization and standard String methods"}
    end

    def attributes(owner,m)
      registrations = m[:macros].select { %i[attribute enum serialize store typed_store].include?(_1[1].name) }.map { _1[2] }
      primary = m[:body].grep(Prism::CallNode).select { _1.name == :primary_key= && Prism::SelfNode === _1.receiver }
      pk = primary.empty? ? "id" : db.literal(primary.last.arguments.arguments.first)
      pk = boot.fetch(owner,{}).fetch("primary_key",pk)
      table = db.tables.fetch(m[:table],{})
      table.each do |key, col|
        read_key = key == "id" ? pk : key
        input = table[read_key]
        unless input
          add(owner,key,:column,col,nil,:primary_key,[m[:site],pk])
          next
        end
        sql_col = col
        col = input
        type = col[:type]
        type = "::#{type}" if type && type != "bool"
        reason = :registration if registrations.include?(read_key)
        adapter = boot.dig(owner,"types",read_key)
        if col[:array] == true && adapter == "ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Array"
          element = Catalog::TYPES[col[:sql_kind]]
          element = "::#{element}" if element && element != "bool"
          type = "::Array[#{element}?]" if element
        elsif col[:sql_kind] == :time && adapter == "ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter"
          type = "::ActiveSupport::TimeWithZone"
        end
        reason ||= :column_type unless type
        if boot.any?
          reason ||= :adapter unless BUILTINS.include?(adapter) || (col[:array] && type && adapter == "ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Array")
          reason ||= :schema_mismatch unless boot.dig(owner,"table") == m[:table] && boot.dig(owner,"columns")&.include?(read_key)
        end
        proof = @inputs.records[[owner,read_key]]
        if proof && boot.dig(owner,"table") == m[:table] && boot.dig(owner,"columns")&.include?(read_key)
          reason = nil
          type = proof[:product]
        end
        if reason == :adapter && type == "::String" && adapter == "ActiveModel::Attributes::Normalization::NormalizedValueType" &&
            boot.dig(owner,"table") == m[:table] && boot.dig(owner,"columns").include?(read_key) &&
            (normalizer = string_normalizer(owner,m,read_key))
          proof = normalizer
          reason = nil
        end
        if reason && (json = json_column(owner,m,read_key,col,adapter))
          proof = json
          type = JsonValues::NAME
          reason = nil
        end
        if (enum = @enums.readers[[owner,read_key]]) && boot.dig(owner,"table") == m[:table]
          proof = enum
          type = "(" + enum[:labels].map(&:dump).join(" | ") + ")"
          reason = nil
        end
        add(owner,key,:column,sql_col,type && "#{type}?",reason,[m[:site],proof,{read_key:, source: col}])
        if read_key != key
          # SQL group(:id) uses the physical column even with a remapped Ruby id.
          physical = sql_col[:type]
          columns[[owner,key]] = "::#{physical}" if physical == "Integer" && !sql_col[:null]
          next
        end
        columns[[owner,key]] = col[:null] ? "#{type}?" : type if signatures.key?([owner,key])
      end
    end

    def run
      scopes, delegates = [], []
      associations = Associations.new(db,boot)
      db.models.each do |owner,m|
        attributes(owner,m)
        m[:macros].each do |site,call,name,opts|
          next unless name.is_a?(String)
          kind = call.name
          args = call.arguments.arguments
          case kind
          when :has_many, :has_one, :belongs_to, :has_and_belongs_to_many
            if kind == :belongs_to && opts["polymorphic"] == true
              reflection = boot.dig(owner,"polymorphic",name)
              reader = boot.dig(owner,"methods",name)
              reason = :polymorphic_origin unless reflection && reflection["macro"] == "belongs_to" &&
                reader && reader["association"] && reader["original"] == name &&
                [reflection["foreign_key"],reflection["foreign_type"]].all? { boot.dig(owner,"columns")&.include?(_1) }
              deps = ["polymorphic","#{owner}.#{name}"]
              reason ||= :revoked if (@inputs.disabled & deps).any?
              evidence = {reflection:,deps:,assumes:"ordinary ActiveRecord targets only, including unsaved assignments",
                          counterexample:"validation or observed scopes alone cannot close the target set"}
              add(owner,name,:association,site,"::ActiveRecord::Base?",reason,[evidence])
              next
            end
            many = %i[has_many has_and_belongs_to_many].include?(kind)
            target, trace = associations.resolve(owner,name)
            reason = target ? nil : :target
            type = many ? "::#{target}::ActiveRecord_Associations_CollectionProxy" : "::#{target}?"
            add(owner,name,:association,site,type,reason,[target,trace])
            edges[[owner,name]] = [target,nil] if !many && signatures.key?([owner,name])
            if many && signatures.key?([owner,name]) && !opts["through"]
              scope = args[1]
              state = if Prism::LambdaNode === scope
                        query.resolve(scope.body,target,{},true)
                      elsif !scope || Prism::KeywordHashNode === scope
                        [target, []]
                      end
              edges[[owner,name]] = state if state
            end
          when :scope then scopes << [owner,name,args[1],site]
          when :delegate then delegates << [owner,name,opts,site]
          when :attribute
            type = Catalog::TYPES[db.literal(args[1]).to_s.to_sym]
            type = "::#{type}" if type && type != "bool"
            add(owner,name,:attribute,site,type && "#{type}?",type ? nil : :adapter)
          end
        end
      end
      concern = Concern.new(self)
      concern.collect
      query.learn(scopes.select { Prism::LambdaNode === _1[2] })
      concern.evaluate
      inputs = ScopeInputs.new(self)
      @params = {}
      inputs.learn(scopes)
      scopes.each do |owner,name,lambda,site|
        state = query.scopes[[owner,name]]
        reason = :scope_body unless state
        domain = state && inputs.domains[[owner,name]]
        reason ||= :parameters if state && !domain
        @params[[owner,"self.#{name}"]] = domain if state && domain
        result = "::#{owner}::ActiveRecord_Relation"
        if boot.dig(owner,"abstract")
          observed = boot.dig(owner,"methods","self.#{name}")
          reason ||= :abstract_origin unless observed && observed["file"] == "active_record/scoping/named.rb" &&
            observed["original"] == name && boot.dig(owner,"sha") == site[:sha]
          result = "::ActiveRecord::Relation"
        end
        add(owner,"self.#{name}",:scope,site,result,reason,[state,domain])
      end
      @delegated = Delegated.new(self,@inputs.disabled)
      delegates.each do |owner,name,opts,site|
        target = opts["to"]
        prefix = opts["prefix"] == true ? target : opts["prefix"]
        key = [owner,target]
        klass = signatures[key]&.delete_suffix("?")&.delete_prefix("::")
        type = signatures[[klass,name]]
        target_model = edges[key]&.last && edges[key].first
        forwarded = [prefix,name].compact.join("_")
        proof = nil
        if target_model
          definitions = db.models[target_model][:body].grep(Prism::DefNode).select do |d|
            Prism::SelfNode === d.receiver && d.name.to_s == name
          end
          if definitions.one? && query.resolve(definitions.first.body,target_model,{},true) == [target_model,[]]
            definition = definitions.first
            params = definition.parameters
            domain = params ? nil : []
            if params && params.requireds.one? && params.compact_child_nodes == params.requireds
              param = params.requireds.first.name
              where = definition.body.body.last
              if Prism::CallNode === where && where.name == :where
                pair = where.arguments&.arguments&.grep(Prism::KeywordHashNode)&.flat_map(&:elements)&.find do |a|
                  Prism::AssocNode === a && Prism::LocalVariableReadNode === a.value && a.value.name == param
                end
                field = pair && db.literal(pair.key)
                sql_type = columns[[target_model,field]]
                domain = [{name: param, type: sql_type, field:}] if sql_type
              end
            end
            if domain
              @params[[owner,forwarded]] = domain
              type = "::#{target_model}::ActiveRecord_Relation"
              proof = [target_model,definition.slice,domain,db.models[target_model][:site]]
            end
          end
        end
        if !type && !prefix && (joined = @delegated.result(owner,target,name,site))
          type, proof = joined
        end
        add(owner,forwarded,:delegate,site,type,type ? nil : :delegate_target,[key,[klass,name],proof])
      end
      Overrides.new(self).run
      @stores = Store.resolve_readers(self,@inputs.disabled)
      query.readers
      @generated = concern.generated
      products = ProductUse.new(db,boot,@inputs.disabled)
      @grouped = GroupedReaders.new(self,@inputs.disabled)
      collections = Collections.new(db,@inputs.disabled,signatures)
      db.calls.each do |site,node|
        result = query.aggregate(node,site[:owner],columns,site[:singleton],site[:extension])
        result ||= products.infer(node)
        result ||= @grouped.infer(node,site[:owner])
        result ||= collections.infer(node,site[:owner])
        result ||= @controllers.infer(node,site)
        rows << {kind: :calculation, site:, name: node.name, expression: node.slice, type: result&.fetch(:type),
                 reason: result ? nil : :query_state, deps: [result]}
      end
    end

    def write(dest)
      raise if File.exist?(dest)
      FileUtils.mkdir_p(dest)
      text = signatures.group_by { |(owner,_),_| owner }.sort.map do |owner, entries|
        methods = entries.map do |key,type|
          args = @params.fetch(key,[]).map { |arg| "#{arg[:optional] ? '?' : ''}#{arg[:type]} #{arg[:name]}" }.join(", ")
          "  def #{key.last}: (#{args}) -> #{type}"
        end
        "class ::#{owner}\n#{methods.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/conditional.rbs",text)
      if text.include?(JsonValues::NAME)
        RBS::Parser.parse_signature(JsonValues::DECLARATION)
        File.write("#{dest}/json_value.rbs",JsonValues::DECLARATION)
      end
      generated = @generated.group_by { _1[:host] }.map do |host, definitions|
        body = definitions.map { |x| "  #{x[:private] ? 'private ' : ''}def #{x[:name]}: () -> #{x[:type]}" }
        "class ::#{host}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(generated)
      File.write("#{dest}/generated.rbs",generated)
      File.write("#{dest}/generated.json", JSON.pretty_generate(@generated))
      @enums.write(dest)
      @grouped.write(dest)
      @delegated.write(dest)
      Outcomes.emit(self,dest)
      RelationMethods.emit(self,dest,@inputs.disabled)
      stores = @stores
      StoreWriters.emit(dest,stores,boot,@inputs.disabled,signatures)
      store_rbs = stores.select { _1[:type] && !_1[:in_catalog] }.group_by { _1[:owner] }.map do |owner, entries|
        body = entries.map { |row| "  def #{row[:name]}: () -> #{row[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(store_rbs)
      File.write("#{dest}/store.rbs",store_rbs)
      File.write("#{dest}/store.json",JSON.pretty_generate(stores))
      products = Products.emit(db,@inputs.disabled)
      value_rbs = products.filter_map { _1[:rbs] }.join
      RBS::Parser.parse_signature(value_rbs)
      File.write("#{dest}/products.rbs",value_rbs)
      File.write("#{dest}/products.json",JSON.pretty_generate(products))
      File.write("#{dest}/ledger.json",JSON.pretty_generate({rows:, verified: false, sources: db.sources, inputs: @inputs.digests, disabled: @inputs.disabled,
        mode: boot.empty? ? "source" : "boot", assumptions: ["default Rails naming and dispatch", "no hidden overrides or custom casts",
          "unscoped query entry and standard SQL columns", "association and scope target names match registration",
          "model-specific sigfactory collection declarations required"], invalidate: "rebuild after any boot, schema, source or lockfile change"}))
      p [dest, rows.group_by { _1[:kind] }.transform_values { |v| [v.count { _1[:type] },v.size] },
         rows.filter_map { _1[:reason] }.tally.sort_by { -_1.last }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  job = RailsFacts::Derive.new(ARGV[0], ARGV[2] ? JSON.parse(File.read(ARGV[2])) : {}, ARGV.drop(3), ENV.fetch("REVOKE","").split(","))
  job.run
  job.write(ARGV[1])
end
