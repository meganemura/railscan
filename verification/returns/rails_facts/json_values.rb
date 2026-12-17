# frozen_string_literal: true

module RailsFacts
  module JsonValues
    NAME = "::sigfactory_json_value"
    DECLARATION = "type sigfactory_json_value = bool | ::Integer | ::Float | ::String | ::Array[#{NAME}?] | ::Hash[::String, #{NAME}?]\n"

    def json_column(owner,m,key,col,adapter)
      deps = ["json_value","#{owner}.#{key}"]
      return if (@inputs.disabled & deps).any?
      return unless boot.dig(owner,"table") == m[:table] && boot.dig(owner,"columns")&.include?(key) &&
        boot.dig(owner,"methods",key,"attribute")
      regs = m[:macros].select { |_,c,k,_| k == key && %i[attribute enum serialize store typed_store].include?(c.name) }
      if adapter == "ActiveRecord::Type::Json" && col[:sql_kind] == :json && regs.empty?
        rule = :native_json
      elsif adapter == "ActiveRecord::Type::Serialized" && regs.one?
        site,call = regs.first
        args = call.arguments.arguments
        return unless call.name == :serialize && args.size == 2 && Prism::KeywordHashNode === args.last
        pairs = args.last.elements
        return unless pairs.one? && Prism::AssocNode === pairs.first && db.literal(pairs.first.key) == "coder" &&
          %w[JSON ::JSON].include?(pairs.first.value.slice)
        rule = :serialized_json
      else
        return
      end
      {deps:,rule:,site:,adapter:,assumes:"standard JSON round trip and no in-place insertion of non-JSON values",
       counterexample:"mutating a returned array or hash can bypass the cast"}
    end
  end
end
