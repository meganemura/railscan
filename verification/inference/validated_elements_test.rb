require_relative "validated_elements"
SRC = <<~CODE
  class Item
    validate :valid_entries
    def valid_entries
      if !entries.is_a?(Array) || entries.empty?
        errors.add :entries, "size"
      elsif !entries.all? { valid_element?(it) }
        errors.add :entries, "type"
      end
    end
    def valid_element?(v)
      if v.is_a?(String) && v.size < 5
        true
      end
    rescue ArgumentError
      false
    end
    def first
      self.class.read(entries.first)
    end
    def match(x)
      check || entries.any? { compare(it, x) }
    end
    def compare(a,b); end
  end
CODE
def derive(src=SRC,other="")
  tree = Prism.parse(src)
  raise unless tree.success?
  cls = tree.value.statements.body.first
  proof = ValidatedElements.proof(cls,"entries") or return []
  ValidatedElements.uses(cls,proof,[src,other]).map { _1[:kind] }
end
raise unless derive==%w[first any]
raise unless derive(SRC,"other.compare(nil,x)")==["first"]
raise unless derive(SRC.sub("all?","any?")).empty?
raise unless derive(SRC.sub("String","Integer")).empty?
raise unless derive(SRC.sub("false","true")).empty?
raise unless derive(SRC.sub("validate :valid_entries","validate :valid_entries, on: :create")).empty?
raise unless derive(SRC.sub("entries.empty?","false")).empty?
raise unless derive(SRC.sub("valid_element?(it)","valid_element?('ok')")).empty?
raise unless derive(SRC.sub("entries.first","entries.last"))==["any"]
raise unless derive(SRC.sub("compare(it, x)","compare(x, it)"))==["first"]
puts "validated element tests OK"
