require "json"
on,off=ARGV.map { JSON.parse(File.read(_1)).fetch("rows") }
raise unless on.size==13 && off.size==13
raise unless on.select { _1["proof"] }.map { _1["entry"] }.sort==%w[hidden saved upvoted]
raise unless off.none? { _1["proof"] }
raise unless [on,off].map { |rows| rows.map { |row| row.except("proof","channels") } }.uniq.one?
def simulate(user,transition)
  return :redirect unless user
  user=nil if transition
  user ? :yield : :cache
end
raise unless simulate(nil,false)==:redirect && simulate(true,false)==:yield && simulate(true,true)==:cache
