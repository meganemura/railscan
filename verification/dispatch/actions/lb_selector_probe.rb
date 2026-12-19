require "nokogiri"
require "json"
raise unless Nokogiri::VERSION=="1.19.7"
class Reader
  attr_reader :entered
  def indirect(k)
    k.is_a?(Hash) ? send(k.values.first) : send(k)
  end
  private
  def take(doc)
    @entered=true
    doc.at_css("link[rel='canonical']").attributes["href"].text
  end
end
reader=Reader.new
[:take,{key: :take}].each do |key|
  begin
    reader.indirect(key)
    raise
  rescue ArgumentError
    raise if reader.entered
  end
end
class Adapting < Reader
  def send(key)
    __send__(key,Nokogiri::HTML('<link rel="canonical" href="/extra">'))
  end
end
raise unless Adapting.new.indirect(:take)=="/extra"
profiles=["","<link rel=canonical>","<link rel=canonical href>","<link rel=canonical href='/news'>"]
events=profiles.map do |markup|
  doc=Nokogiri::HTML(markup)
  raise unless doc.instance_of?(Nokogiri::HTML4::Document)
  begin
    reader.__send__(:take,doc).class.name
  rescue NoMethodError=>e
    raise unless e.receiver.nil?
    e.name.to_s
  end
end
raise events.inspect unless events==%w[attributes text String String]
p events
