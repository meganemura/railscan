# Synthetic loop only. No transport.
def attempt(items)
  raise ArgumentError if items.empty?
  items.each do |item|
    return yield(item)
  rescue RangeError
    raise if item==items.last
  end
end
raise unless attempt([1,2]) { |i| raise RangeError if i==1; "ok" }=="ok"
begin
  attempt([1,2]) { raise RangeError }
  raise "unexpected exit"
rescue RangeError
end
# Without stability, a failed first item can exhaust the loop normally.
items=[1,2]
result=attempt(items) { items.clear; raise RangeError }
raise unless result==[]
