# A reflection guard using interpolation does not in itself bind the send.
class ExampleAttribute
  def body = :document
  def other = 42
  def lookup(name)
    public_send(name) if "markdown_#{name}" == "markdown_body"
  end
end
class DifferentSpelling
  def to_str = "other"
  def to_s = "body"
end
example=ExampleAttribute.new
raise unless example.lookup(:body)==:document && example.lookup("body")==:document
raise unless example.lookup("other").nil?
raise unless example.lookup(DifferentSpelling.new)==42
puts "guard and send disagree"
