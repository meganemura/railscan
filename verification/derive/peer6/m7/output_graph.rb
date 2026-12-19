# Add independent result facts. No held input or withdrawn method signature
# is reinstated; callers depend on the trace, not on an edited declaration.
def output_edges(rules)
  by=rules.to_h{|r|[r["head"],r]}
  add=lambda do |id,needs,meaning|
    raise if by.key?(id)
    rules<<{"head"=>id,"current"=>true,"needs"=>needs,"meaning"=>meaning}
    by[id]=rules.last
  end
  add.call(851000,[],"RecordExit on each retained row: ordinary to_s, strip, downcase, presence, nonempty selection, canonical guard, standard Array and map for every reached value, no escape")
  add.call(851001,[],"Batch covers all constructed elements; ordinary dispatch and no hidden stores, frame stable through allocation and freeze")
  add.call(851002,[],"Cache begins cold, replace only by normal resolve, hit returns existing record; providers immutable throughout, no reentry or external assignment")
  add.call(851003,[851000,740310],"DatedFields.normal, all normalized fields inhabit constructor keyword bounds")
  add.call(851004,[851003,851001,501013,501004],"DatedFields.batch, each retained element is a provider")
  add.call(851005,[851004,851002,501014,740322],"DatedFields.cached, cached resolution always holds a provider array")
  {321=>[[322,323,307,501014],[851005]],303=>[[321,307,501015],[321,851005,501015]]}.each do |id,(was,now)|
    raise unless by[id]["needs"]==was
    by[id]["needs"]=now
  end
  (289..292).each do |id|
    raise unless by[id]["needs"]==[316,501013]
    by[id]["needs"]=[851003,851001,501013]
  end
end

def nested_edges(rules)
  # The original frame premise remains mandatory. Array identity and
  # element preservation are additional obligations at each exposed reader.
  {286=>852001,288=>852002}.each do |reader,id|
    raise if rules.any?{|r|r["head"]==id}
    rules<<{"head"=>id,"current"=>true,"needs"=>[],
      "meaning"=>"NestedFrame.exactly on all returned arrays at reader #{reader}; complete alias updates"}
    r=rules.find{|x|x["head"]==reader}
    raise unless r["needs"].include?(501022)
    r["needs"]<<id
  end
end

def receiver_edges(rules)
  by=rules.to_h{|r|[r["head"],r]}
  {853001=>["ordinary initialized hosts reader still yields an Array; no element constraint",[290,296,501022]],
   853002=>["ordinary membership trace, comparison effects preserve path premises; no early non-bool return",[853001]],
   853003=>["ordinary Array map, no escaping callbacks, every retained interpolation converts to a String",[853001]],
   853004=>["attributes yields Array, ordinary include?; comparisons preserve attribute_nodes iteration and do not escape",[289,501022]]
  }.each do |id,(meaning,deps)|
    raise if by.key?(id)
    rules<<{"head"=>id,"current"=>true,"needs"=>deps,"meaning"=>meaning}
  end
  {284=>853002,287=>853003}.each do |id,proof|
    r=by.fetch(id)
    raise unless r["needs"].include?(288)
    r["needs"]=(r["needs"]-[288])+[proof]
  end
  by.fetch(342)["needs"]<<853004
end
