require "action_controller"

def keyword_shape(**values)
  [values.values.map(&:class),values.key?(:data)]
end
def forward(**values)
  keyword_shape(**values)
end
normal=forward(toolbar:"bar",required:true)
extra=forward(toolbar:"bar",required:true,data:"extra")
raise unless normal.first.uniq.sort_by(&:name)==[String,TrueClass]
raise unless extra.first.uniq==normal.first.uniq && extra.last && !normal.last
cases=[{}, {name:"body"}, {name:[1]}, {name:{key:1}}, {name:false}]
types=cases.map { |attrs| ActionController::Parameters.new(attrs)[:name].class }
raise unless types==[NilClass,String,Array,ActionController::Parameters,FalseClass]
raise unless (types + [:body.class]).uniq.size==6
puts "same value set, different key presence; input union includes missing and nested"
values=cases.map { |attrs| ActionController::Parameters.new(attrs)[:name] } + [:body,1.5,true]
raise unless values.select { |v| v.to_s=="body" }==["body",:body]
custom=Object.new
def custom.to_s = "body"
raise unless custom.to_s=="body" && ![String,Symbol].include?(custom.class)
