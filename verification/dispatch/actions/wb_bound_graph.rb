require "json"
# Successful guard, then public lookup, then reader || builder on normal paths.
module BoundGraph
  RULES={
    key: %i[reflection domain inventory interpolation stable_value],
    target: %i[key closed_receivers kernel_public_send lookup_prefix visibility definition_epoch],
    read: %i[target reader_contract],
    fallback: %i[read builder_contract],
    result: %i[read fallback],
    wrapper: %i[result implicit_nil]
  }.freeze
  INPUTS=RULES.values.flatten.uniq-RULES.keys
  def self.emit(hold)
    raise unless (hold-INPUTS).empty?
    live=INPUTS-hold
    RULES.each{|k,v| live << k if (v-live).empty?}
    {rules:RULES,assumed:INPUTS-hold,missing:hold,live:live & RULES.keys,
     candidate:("Page#body" if live.include?(:target)),
     success:("::ActionText::Markdown" if live.include?(:result)),
     wrapper:("::ActionText::Markdown?" if live.include?(:wrapper)),
     verified:false,rename:false}
  end
end
puts JSON.pretty_generate(BoundGraph.emit(ARGV.map(&:to_sym))) if $PROGRAM_NAME==__FILE__
