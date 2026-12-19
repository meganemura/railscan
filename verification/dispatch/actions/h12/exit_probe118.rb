require_relative "exit117"
def scan(body,tail="@x.size")
  hits = []
  Exit117.scan("def f; if !@x; #{body}; end; #{tail}; end") { |_,_,deps| hits << deps }
  hits
end
raise unless scan("return").size==1
raise unless scan("render :index and return").first.include?("truthy_render")
raise unless scan("render :index").empty?
raise unless scan("return","@x=nil; @x.size").empty?
raise unless scan("return","-> { @x.size }").empty?
raise unless scan("return","[1].each { @x.size }").empty?
class Example
  def render(*) = false
  def f
    if !@x
      render :index and return
    end
    @x.nil?
  end
end
raise unless Example.new.f
