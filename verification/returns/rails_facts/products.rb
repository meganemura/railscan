# frozen_string_literal: true

module RailsFacts
  class Products
    # Field variables express construction-site equality. They do not assert
    # that every instance of a value class has the same concrete field types.
    def self.emit(db, disabled)
      db.data.map do |site,owner,call|
        fields = (call.arguments&.arguments || []).map { Prism::SymbolNode === _1 ? _1.unescaped : nil }
        entry = {site:, owner:, fields:, verified: false, deps: ["Data.define",owner]}
        next entry.merge(held: :revoked) if (entry[:deps] & disabled).any?
        next entry.merge(held: :shape) unless fields.any? && fields.uniq == fields && fields.all? { |f| f && /\A[a-z_]\w*\z/.match?(f) }
        if call.block
          next entry.merge(held: :block) unless Prism::BlockNode === call.block && Prism::StatementsNode === call.block.body
          next entry.merge(held: :override) unless call.block.body.body.all? do |method|
            Prism::DefNode === method && !method.receiver && !(fields + ["initialize"]).include?(method.name.to_s)
          end
        end
        vars = fields.each_index.map { "Field#{_1}" }
        params = "[#{vars.join(', ')}]"
        args = vars.zip(fields).map { |v,f| "#{v} #{f}" }.join(", ")
        kw = vars.zip(fields).map { |v,f| "#{f}: #{v}" }.join(", ")
        methods = vars.zip(fields).map { |v,f| "  def #{f}: () -> #{v}" }
        %w[new `[]`].each do |name|
          methods << "  def self.#{name}: #{params} (#{args}) -> ::#{owner}#{params}"
          methods << "    | #{params} (#{kw}) -> ::#{owner}#{params}"
        end
        entry.merge(rbs: "class ::#{owner}#{params} < ::Data\n#{methods.join("\n")}\nend\n")
      end
    end
  end
end
