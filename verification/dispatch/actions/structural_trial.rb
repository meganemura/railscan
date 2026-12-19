require_relative "structural_exit"
def method_from(code)
  Prism.parse(code).value.statements.body.first
end
source=<<~RUBY
  def select_window(input)
    size = duration
    input.where(created_at: Clock.since(size)..)
  end
RUBY
raise unless forwarding(method_from(source))
[source.sub("input.where","input&.where"), source.sub("size =","input ="),
 source.sub("input.where","another.where"),source.sub("..)", "..42)"),
 source.sub("size = duration","return false if blocked")].each do |s|
  raise if forwarding(method_from(s))
end
# Synthetic dispatch witness, no application code executed.
class Form
  def path(v)
    opts={name:v.domain}
    v.banned_at ? enable_path(opts) : change_path(opts)
  end
end
value=Struct.new(:domain,:banned_at)
form=Form.new
[true,false].each do |flag|
  begin
    form.path(value.new("sample",flag))
    raise
  rescue NoMethodError => e
    raise unless e.name==(flag ? :enable_path : :change_path)
  end
end
module Routes
  def enable_path(*) = "ok"
  def change_path(*) = 123
end
form.singleton_class.prepend(Routes)
raise unless form.path(value.new("sample",true))=="ok"
raise unless form.path(value.new("sample",false))==123
