# Isolated writer semantics. No application code.
class Writer
  def append=(value)
    @seen=value
    :ignored
  end
  attr_reader :seen
end
writer=Writer.new
literal="payload".freeze
raise unless (writer.append=literal).equal?(literal) && writer.seen.equal?(literal)
raise unless writer.public_send(:append=,literal)==:ignored
raise unless [0].map{next 7; writer.append=literal}==[7]
inner=-> { writer.append="inner".freeze }
raise unless (writer.append=inner.call)=="inner"
raise unless (writer.append=Object.new).class==Object
