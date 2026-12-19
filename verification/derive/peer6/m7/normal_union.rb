# Independent MRI witnesses for normal returns and missing branches.
def assign(x)
  x ||= yield
end
def scan(bound)
  i=0
  while i<bound
    i+=1
    break String if i==3
  end
end
raise unless assign(0){raise}==0
raise unless assign(false){"s"}=="s"
raise unless assign(nil){false}==false
raise unless assign(nil){nil}.nil?
raised=false
begin
  assign(nil){raise KeyError}
rescue KeyError
  raised=true
end
raise unless raised
raise unless (0..4).map{|n|scan(n)}==[nil,nil,nil,String,String]
