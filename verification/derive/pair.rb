# frozen_string_literal: true

module Pair
  def pair(row)
    owner,_,name = row[:key]
    return unless row[:params].empty?
    klass = Regexp.escape(owner.delete_prefix("::"))
    declarations = File.read("#{@root}/#{row[:path]}").scan(/^#{klass} = Struct\.new\(:(\w+), :(\w+)\) do$/)
    return unless declarations.one?
    x,y = declarations.first
    return unless x != y && row[:body] == "[#{x}, #{y}]"
    add(row,-1,"pair",["Struct.new positional or keyword, missing values nil",
      "independent field domains include all subsequent writes through aliases",
      "no cross-field indexed writes outside domains","stable reader dispatch","members/#{x}/#{y}"])
  end

  def self.specialize(s,owner,fields)
    a,b = fields
    header = "class #{owner} < ::Struct[untyped]"
    raise owner unless s.lines.grep(/^class /).map(&:strip) == [header]
    s.sub!(header,"class #{owner}[X, Y] < ::Struct[X | Y | nil]")
    [[a,"X"],[b,"Y"]].each do |field,var|
      raise field unless s.sub!("def #{field}: () ?{ (?) -> untyped } -> untyped",
        "def #{field}: () ?{ (?) -> untyped } -> #{var}?")
      raise field unless s.sub!("def #{field}=: (untyped) ?{ (?) -> untyped } -> untyped",
        "def #{field}=: (#{var}?) ?{ (?) -> untyped } -> #{var}?")
    end
    ["self.new","self.`[]`"].each do |ctor|
      indent = " " * (ctor.size + 6)
      before = "def #{ctor}: (?untyped #{a}, ?untyped #{b}) ?{ (?) -> untyped } -> instance\n" \
        "#{indent}| (?#{a}: untyped, ?#{b}: untyped) ?{ (?) -> untyped } -> instance"
      after = "def #{ctor}: [P, Q] (?P #{a}, ?Q #{b}) ?{ (?) -> untyped } -> #{owner}[P, Q]\n" \
        "#{indent}| [P, Q] (?#{a}: P, ?#{b}: Q) ?{ (?) -> untyped } -> #{owner}[P, Q]"
      raise ctor unless s.sub!(before,after)
    end
  end
end
