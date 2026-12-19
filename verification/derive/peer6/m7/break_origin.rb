def forward(&callback)
  [1].each(&callback)
  :after
end
def outer(&callback)
  forward(&callback)
  :outer
end
def escaped(&callback)
  callback
end
actual = [
  [1].each { break },
  [1].reverse_each { break "s" },
  outer { break "s" },
  outer { break },
  outer { next "s" },
  outer { loop { break "s" } },
  outer { -> { break "s" }.call },
  [].each { break "s" },
  outer { [1].each { break } },
  outer { break 1,2 }
]
raise unless actual == [nil,"s","s",nil,:outer,:outer,:outer,[],:outer,[1,2]]
late = escaped { break "s" }
begin
  late.call
  raise "stale origin accepted"
rescue LocalJumpError
  p actual
end
a = [1].each { begin; break 1; ensure; break "s"; end }
b = [1].each { begin; break 1; ensure; nil; end }
raise unless a=="s" && b==1
