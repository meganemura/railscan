# Model a view host, keeping the missing mixin explicit.
require "action_view"
require "action_view/base"
require "json"
require "digest"
module TimeAgoInWords; end
root=ARGV.fetch(0)
files=%w[application hats users].map{|name|"app/helpers/#{name}_helper.rb"}
files.each{|path|load File.join(root,path)}
host=Class.new(ActionView::Base){include ApplicationHelper,HatsHelper,UsersHelper}
if ENV["SHADOW"]
  module AlternateMarkup
    def content_tag(*) = 42
  end
  host.prepend(AlternateMarkup)
  raise unless host.new(ActionView::LookupContext.new([]),{},nil).link_to("a","/")==42
end
methods=%i[content_tag link_to raw image_tag tag].to_h do |name|
  m=host.instance_method(name)
  list=[]
  while m
    path,line=m.source_location
    list << [m.owner.name,Digest::SHA256.file(path).hexdigest,line]
    m=m.super_method
  end
  [name,list]
end
puts JSON.pretty_generate({methods:,files:files.to_h{|f|[f,Digest::SHA256.file(File.join(root,f)).hexdigest]},rails:ActionView.version.to_s,stub:"TimeAgoInWords"})
