require "active_model"
class Example
  include ActiveModel::Validations
  attr_accessor :title
end
options={maximum:42}
result=Example.validates(:title,length:options,presence:true,if:-> { true },allow_blank:false)
raise unless result=={length:options,presence:true} && result[:length].equal?(options)
options[:maximum]="changed"
raise unless result[:length][:maximum]=="changed"
raise unless Example.validates(:title,presence:false)=={presence:false}
p result
