require "rails-html-sanitizer"
base=Rails::HTML::PermitScrubber
raise unless Rails::Html::PermitScrubber.equal?(base)
stop,go=[:STOP,:CONTINUE].map{|k|base.const_get(k)}
raise unless [stop,go].all?{|x|x.instance_of?(Object) && x.frozen?}
raise if stop.equal?(go)
class SampleParent
  def scrub(value) = value
end
class SampleChild < SampleParent
  def scrub(value)
    super.tap { :ignored }
  end
end
[stop,go].each{|value|raise unless SampleChild.new.scrub(value).equal?(value)}
class Escape < SampleParent
  def scrub(value)
    super.tap { break :different }
  end
end
raise unless Escape.new.scrub(go)==:different
SampleParent.prepend(Module.new{def scrub(value) = :other})
raise unless SampleChild.new.scrub(go)==:other
puts "constant classes, identity, break and changed super ok"
