require "action_controller"
require "json"
require "digest"
module TimeAgoInWords; end
file=File.join(ARGV.fetch(0),"app/helpers/application_helper.rb")
load file
klass=Class.new(ActionController::Base){include ApplicationHelper}
if ENV["MISSING"]
  module CustomMissing
    def method_missing(name,*args,**kwargs)
      return 42 if name==:content_tag
      super
    end
  end
  klass.prepend(CustomMissing)
  raise unless klass.new.divider_tag==42
end
selectors=%i[content_tag raw image_tag link_to method_missing divider_tag]
owners=selectors.to_h do |name|
  m=begin
    klass.instance_method(name)
  rescue NameError
    nil
  end
  [name,m ? [m.owner.name,m.source_location] : nil]
end
puts JSON.generate({pin:Digest::SHA256.file(file).hexdigest,owners:})
