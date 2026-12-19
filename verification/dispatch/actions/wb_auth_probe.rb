require "active_support/string_inquirer"
class ProbeJar
  def []=(_key,options)
    options[:value]="signed"
    options[:path]="/"
    :ignored
  end
end
alias_tag=tag=ActiveSupport::StringInquirer.new("")
raise if tag.oauth_token?
alias_tag.replace("oauth_token")
raise unless tag.oauth_token?
jar=ProbeJar.new
result=(jar[:slot]={value:"prior",httponly:true,same_site: :lax})
raise unless result in {value:"signed",httponly:true,same_site: :lax,path:"/"}
puts "alias tag changed; writer returned symbol; assignment kept mutated hash"
