require "active_support/core_ext/object/blank"
Resolution=Struct.new(:source,:entries,:providers)
Entry=Struct.new(:csp_sources)
def sources(r)
  if !r.entries.nil?
    r.providers.flat_map(&:csp_sources).uniq.presence || [:none]
  end
end
raise unless sources(Resolution.new([],nil,[])).nil?
raise unless sources(Resolution.new([],[],[]))==[:none]
entry=Entry.new(["a","a"])
r=Resolution.new([],[],[entry].freeze).freeze
raise unless sources(r)==["a"]
# A frozen container does not guarantee its contents' contracts.
entry.csp_sources=[42]
raise unless sources(r)==[42]
raise unless Resolution.new([],[],false).freeze.providers==false
