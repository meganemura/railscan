require_relative "memo_elements"
def check(body,**options)
  s = "ref = holder.rows\n#{body}\nholder.flags"
  MemoElements.solve(s,{source:Digest::SHA256.hexdigest(s),boot:"fixture",closed:true,standard:true,
    owners:["ActiveRecord::Core","NilClass"],model:"Order",holder: :holder,reader: :rows,consumer: :flags}.merge(options))
end
raise unless check("ref << Order.new; copy = ref.dup; copy << nil")[:returns] == "::Array[true]"
raise unless check("copy = ref; ref = ref.dup; copy << nil")[:returns] == "::Array[bool]"
raise unless check("copy = ref; copy = copy.dup; copy << nil")[:returns] == "::Array[true]"
raise unless check("copy = holder.rows; copy << nil")[:returns] == "::Array[bool]"
raise if check("mutate(ref)")
raise if check("ref << other")
raise if check("ref << nil",closed:false)
raise if check("ref << nil",source:"old")
raise if check("ref << nil",owners:["Order","NilClass"])
guards = {stable_guards:[:@flag]}
split = "copy = ref.dup; copy = ref if @flag; copy << nil"
raise if check(split)
raise unless check(split,**guards)[:returns] == "::Array[bool]"
raise unless check(split+" unless @flag",**guards)[:returns] == "::Array[true]"
raise unless check(split+" if @flag",**guards)[:returns] == "::Array[bool]"
raise if check(split+"; @flag = false",**guards)
raise if check("copy = ref if @flag; copy << nil",**guards)
raise if check("if @flag; copy = ref; else; mutate(ref); end",**guards)
