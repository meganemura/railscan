def path(input, allowed, pattern)
  username, size=input.scan(pattern).first
  size=size.to_i
  return :rejected unless allowed.include?(size)
  username
end
allowed=[16,32,100,200]
pattern=/\A(.+)-(\d+)\z/
raise unless path("a-16",allowed,pattern)=="a"
raise unless path("no-match",allowed,pattern)==:rejected
raise unless path("no-match",allowed+[0],pattern).nil?
raise unless path("-16",allowed,/\A(.+)?-(\d+)\z/).nil?
p :ok
