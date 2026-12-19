def route(**options)
  data=options.delete(:data) || {}
  data[:controller]="example"
  data
end
raise unless route(method: :put)=={controller:"example"}
# Identical value type, different key. The rest value bound loses the distinction.
begin
  route(data: :put)
  raise
rescue NoMethodError => e
  raise unless e.name==:[]=
end
options={method: :put}
copy=options
copy[:data]={}
raise unless route(**options).equal?(copy[:data])
puts "absence lost after alias write; nested hash shared"
