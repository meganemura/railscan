# frozen_string_literal: true

module RailsFacts
  class Delegated
    ORIGIN = "active_record/delegated_type.rb"

    def initialize(job,disabled)
      @job, @db, @boot, @disabled = job,job.db,job.boot,disabled
      @rows, @roles = [], {}
      @db.models.each do |owner,model|
        model[:body].grep(Prism::CallNode).each do |call|
          next unless call.name == :delegated_type && !call.receiver
          register(owner,model,call)
        end
      end
    end

    def register(owner,model,call)
      role = @db.literal(call.arguments&.arguments&.first)
      return unless role && role.match?(/\A[a-z_]\w*\z/)
      types = @boot.dig(owner,"delegated",role)
      reflection = @boot.dig(owner,"polymorphic",role)
      return unless Array === types && types.any? && types.uniq == types &&
        types.all? { @db.models.key?(_1) && @boot.key?(_1) }
      return unless reflection && reflection["macro"] == "belongs_to" && !@db.options(call).key?("primary_key")
      methods = @boot.fetch(owner).fetch("methods")
      return unless methods.dig(role,"association")
      deps = ["delegated_type","#{owner}.#{role}"]
      return unless (deps & @disabled).empty?
      evidence = {owner:,role:,types:,reflection:,site:@db.site(model[:site][:path],call),deps:,
                  verified:false,assumes:"registered targets only, consistent type and foreign key, standard dispatch"}
      @roles[[owner,role]] = evidence
      entries = {"self.#{role}_types"=>"::Array[::String]","#{role}_name"=>"::ActiveSupport::StringInquirer"}
      types.each do |type|
        plural = type.tableize.tr("/","_")
        stem = plural.singularize
        entries["self.#{plural}"] = "::#{owner}::ActiveRecord_Relation"
        entries["#{stem}?"] = "bool"
        entries[stem] = "::#{type}?"
        entries["#{stem}_id"] = @job.signatures[[owner,reflection["foreign_key"]]]
      end
      entries.each do |name,type|
        runtime = methods[name]
        origin = name.start_with?("self.") && name != "self.#{role}_types" ? "active_record/scoping/named.rb" : ORIGIN
        valid = runtime && runtime["file"] == origin && runtime["original"] == name.delete_prefix("self.") &&
          !@job.signatures.key?([owner,name]) && !@disabled.include?("#{owner}.#{name}")
        @rows << evidence.merge(name:,type:valid ? type : nil,runtime:)
      end
    end

    def result(owner,role,name,site)
      evidence = @roles[[owner,role]] or return
      method = @boot.dig(owner,"methods",name)
      return unless method && method["line"] == site[:line] && method["sha"] == site[:sha] && method["original"] == name
      origins = evidence[:types].map do |target|
        runtime = @boot.dig(target,"methods",name) or return
        path = runtime["file"]&.match(%r{/(app/.*[.]rb)\z})&.[](1)
        return unless path && @db.sources[path] == runtime["sha"] && runtime["original"] == name
        defs = @db.tree(path).grep(Prism::DefNode).select { _1.name.to_s == name && _1.location.start_line == runtime["line"] }
        return unless defs.one? && !defs.first.parameters
        body = defs.first.body
        return unless Prism::StatementsNode === body && body.body.one?
        expr = body.body.first
        type = if Prism::NilNode === expr
                 "nil"
               elsif Prism::CallNode === expr && !expr.receiver && !expr.arguments && !expr.block
                 @job.signatures[[target,expr.name.to_s]]
               elsif Prism::CallNode === expr && expr.receiver&.slice == "ERB::Util" && expr.name == :html_escape
                 "::String"
               end
        return unless type
        {target:,runtime:,type:,expression:expr.slice}
      end
      union = origins.map { _1[:type] }.uniq
      nullable = union.any? { _1 == "nil" || _1.end_with?("?") }
      members = union.reject { _1 == "nil" }.map { _1.delete_suffix("?") }.uniq
      return if members.empty?
      combined = members.one? ? members.first : "(#{members.join(' | ')})"
      [nullable ? "#{combined}?" : combined,evidence.merge(origins:,method:)]
    end

    def write(dest)
      text = @rows.select { _1[:type] }.group_by { _1[:owner] }.map do |owner,entries|
        body = entries.map { |r| "  def #{r[:name]}: () -> #{r[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/delegated.rbs",text)
      File.write("#{dest}/delegated.json",JSON.pretty_generate(@rows))
    end
  end
end
