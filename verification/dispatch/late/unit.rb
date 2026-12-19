require_relative "paths"

# One complete, isolated input, including entry and all app definitions.
# Do not accept a method fragment as a substitute for this inventory.
module ClosedUnit
  module_function
  PREMISES = %i[isolated_namespace only_script_entry standard_bootstrap
                stable_builtins no_ambient_execution no_external_reentry].freeze

  def render(caller_src,host)
    "class Ticket; end\n#{host}\nclass Relay\n#{caller_src}\ndef consume(item); item; end\nend\nRelay.new.run(Feed.new)\n"
  end

  def check(source,premises:[])
    digest = Digest::SHA256.hexdigest(source)
    reject = ->(why) { {sha:digest,keep:false,gaps:[why]} }
    parsed = Prism.parse(source)
    return reject.call(:parse) unless parsed.success?
    top = parsed.value.statements.body
    return reject.call(:inventory) unless top.size == 4 && top.take(3).all? { Prism::ClassNode === _1 }
    _,feed,relay,entry = top
    return reject.call(:entry) unless Prism::StatementsNode === relay.body && relay.body.body.size == 2
    run = relay.body.body.first
    return reject.call(:source) unless Prism::DefNode === run && render(run.slice,feed.slice) == source
    info = Late.source_info(run.slice)
    return reject.call(:caller) unless info
    needed = PREMISES.dup
    needed << Late::FORWARD if info[:forward]
    missing = needed - premises
    return {sha:digest,keep:false,gaps:missing} unless missing.empty?

    # No fixture-supplied receiver names, trace observations or asserted
    # per-method frame flags. Fresh, disjoint classes, sole direct entry,
    # empty element class and inert sink follow from the source match.
    facts = Late::REQUIRED + (info[:forward] ? [Late::FORWARD] : [])
    path = LatePaths.new(run.slice,feed.slice).check(facts:)
    {sha:digest,keep:path[:keep],gaps:path[:gaps],required:needed,
     offsets:[entry,run,feed].map { |n| [n.location.start_offset,n.location.end_offset] },path:}
  end

  def valid?(record,source,premises:[])
    record[:keep] == true && check(source,premises:) == record
  end
end
