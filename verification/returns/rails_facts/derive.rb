# frozen_string_literal: true

require_relative "catalog"
require_relative "query"
require_relative "concern"
require_relative "scope_inputs"
require_relative "associations"
require "rbs"
require "fileutils"

module RailsFacts
  class Derive
    BUILTINS = %w[ActiveModel::Type::String ActiveRecord::Type::Text ActiveRecord::Type::Date
      ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter ActiveModel::Type::Boolean
      ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer ActiveModel::Type::Integer
      ActiveModel::Type::Float ActiveModel::Type::Decimal ActiveRecord::Type::DateTime
      ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Integer].freeze
    attr_reader :db, :rows, :columns, :edges, :query, :signatures, :boot
    def initialize(root, boot = {})
      @db = Catalog.new(root)
      @boot = boot
      @rows, @columns, @edges, @signatures = [], {}, {}, {}
      @query = Query.new(db,edges)
    end

    def add(owner, name, kind, site, type, reason, deps = [])
      key = [owner,name]
      reason = :override if db.models.fetch(owner)[:defs].include?(name.delete_prefix("self."))
      reason = :collision if signatures.key?(key)
      reason = :invalid_name unless name.match?(/\A(self\.)?[a-z_]\w*[!?]?\z/i)
      if boot.any?
        observed = boot.dig(owner,"methods",name)
        reason = :not_observed unless observed
      end
      reason ||= :unknown unless type
      signatures[key] = type unless reason
      rows << {owner:, name:, kind:, site:, type: reason ? nil : type, reason:, deps:, observed: boot.dig(owner,"methods",name)}
    end

    def attributes(owner,m)
      registrations = m[:macros].select { %i[attribute enum serialize store typed_store].include?(_1[1].name) }.map { _1[2] }
      db.tables.fetch(m[:table],{}).each do |key, col|
        type = col[:type]
        type = "::#{type}" if type && type != "bool"
        reason = :registration if registrations.include?(key)
        reason ||= :column_type unless type
        if boot.any?
          reason ||= :adapter unless BUILTINS.include?(boot.dig(owner,"types",key))
          reason ||= :schema_mismatch unless boot.dig(owner,"table") == m[:table] && boot.dig(owner,"columns")&.include?(key)
        end
        add(owner,key,:column,col,type && "#{type}?",reason,[m[:site]])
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
            many = %i[has_many has_and_belongs_to_many].include?(kind)
            target, trace = associations.resolve(owner,name)
            reason = target ? nil : :target
            type = many ? "::#{target}::ActiveRecord_Associations_CollectionProxy" : "::#{target}?"
            add(owner,name,:association,site,type,reason,[target,trace])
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
        add(owner,"self.#{name}",:scope,site,"::#{owner}::ActiveRecord_Relation",reason,[state,domain])
      end
      delegates.each do |owner,name,opts,site|
        target = opts["to"]
        prefix = opts["prefix"] == true ? target : opts["prefix"]
        key = [owner,target]
        klass = signatures[key]&.delete_suffix("?")&.delete_prefix("::")
        type = signatures[[klass,name]]
        target_model = edges[key]&.first
        if target_model
          definitions = db.models[target_model][:body].grep(Prism::DefNode).select do |d|
            Prism::SelfNode === d.receiver && d.name.to_s == name && !d.parameters
          end
          if definitions.one? && query.resolve(definitions.first.body,target_model,{},true) == [target_model,[]]
            type = "::#{target_model}::ActiveRecord_Relation"
          end
        end
        add(owner,[prefix,name].compact.join("_"),:delegate,site,type,type ? nil : :delegate_target,[key,[klass,name]])
      end
      @generated = concern.generated
      db.calls.each do |site,node|
        result = query.aggregate(node,site[:owner],columns,site[:singleton])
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
      generated = @generated.group_by { _1[:host] }.map do |host, definitions|
        body = definitions.map { |x| "  #{x[:private] ? 'private ' : ''}def #{x[:name]}: () -> #{x[:type]}" }
        "class ::#{host}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(generated)
      File.write("#{dest}/generated.rbs",generated)
      File.write("#{dest}/generated.json", JSON.pretty_generate(@generated))
      File.write("#{dest}/ledger.json",JSON.pretty_generate({rows:, verified: false, sources: db.sources,
        mode: boot.empty? ? "source" : "boot", assumptions: ["default Rails naming and dispatch", "no hidden overrides or custom casts",
          "unscoped query entry and standard SQL columns", "association and scope target names match registration",
          "model-specific sigfactory collection declarations required"], invalidate: "rebuild after any boot, schema, source or lockfile change"}))
      p [dest, rows.group_by { _1[:kind] }.transform_values { |v| [v.count { _1[:type] },v.size] },
         rows.filter_map { _1[:reason] }.tally.sort_by { -_1.last }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  job = RailsFacts::Derive.new(ARGV[0], ARGV[2] ? JSON.parse(File.read(ARGV[2])) : {})
  job.run
  job.write(ARGV[1])
end
