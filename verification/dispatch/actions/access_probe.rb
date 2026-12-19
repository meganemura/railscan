# Distinguish the two-key guard from an independent optional pair.
def forward(editors, readers, success, guard)
  return :reject if guard && editors.nil? != readers.nil?
  return :skip unless success && editors
  [editors,readers]
end
cases = [nil,[],[1]].repeated_permutation(2).to_a.product([true,false])
[true,false].each do |guard|
  forwarded = cases.map { |(e,r),ok| forward(e,r,ok,guard) }.grep(Array)
  bad = forwarded.count { |_,r| r.nil? }
  raise unless [forwarded.size,bad] == (guard ? [4,0] : [6,2])
end
