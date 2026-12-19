require_relative "probe"
load File.expand_path("impl.rb.txt", __dir__)
probe=Probe.new
values=[probe.a(1,id:1),probe.b(1,proc{}),probe.c(1),probe.d(1),
        probe.h(1),probe.h(1,{id:1}),probe.k(1),probe.k(1,{id:1})]
raise unless values==["hash","block",1,1,1,"hash",1,"hash"]
p values
