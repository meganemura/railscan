require_relative "captured_selector"
def resolve(arg=":open",inner="send(key)",prefix="",formal="")
  tree=Prism.parse("def install(key); #{prefix} define_method(:access) { #{formal} #{inner} }; end; install(#{arg})")
  raise unless tree.success?
  defn,call=tree.value.statements.body
  CapturedSelector.sites(defn,CapturedSelector.bindings(defn,call)).values
end
raise unless resolve==[["access",:key,"open"]]
raise unless resolve("name").empty?
raise unless resolve("*names").empty?
raise unless resolve(":open","send(key)","key=:close;").empty?
raise unless resolve(":open","send(key)","","|key|").empty?
raise unless resolve(":open","send(key)","","|;key|").empty?
raise unless resolve(":open","send(key, 1)").empty?
raise unless resolve(":open","send(key) { 1 }").empty?
class Trial
  def self.install(key)
    define_method(:access) { send(key) }
  end
  def first = 1
  def second = 2
end
Trial.install(:first)
old=Trial.new.method(:access)
Trial.install(:second)
raise unless old.call==1 && Trial.new.access==2
puts "old handle and current dispatch diverge"
