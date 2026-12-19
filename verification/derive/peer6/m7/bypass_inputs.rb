require "prism"
require "json"
require "digest"
out=ARGV.fetch(0)
forms=["","def fail = nil","define_method('fail'){ nil }","define_method(:fail){ nil }",
       "attr_reader :fail","attr_accessor :fail","define_method('fail'){ raise RuntimeError }"]
inputs=forms.product([true,false],[true,false]).map do |decl,bypass,guard|
  body=guard ? 'if ok; @label="ok"; else; fail; end' : '@label="ok"'
  src="class Subject; attr_reader :label; def initialize(ok); #{body}; end; #{decl}; #{bypass ? 'def self.blank = allocate' : ''}; end"
  ast=Prism.parse(src)
  raise unless ast.success?
  xs=ast.value.statements.body.first.body.body
  init=xs.find{|x|Prism::DefNode===x && x.name==:initialize}
  tail=init.body.body.fetch(0)
  guarded=Prism::IfNode===tail
  raise unless (guarded ? tail.statements.body.first : tail).slice=='@label="ok"'
  raise if guarded && tail.subsequent.statements.body.map(&:slice)!=["fail"]
  skip=xs.any?{|x|Prism::DefNode===x && x.receiver && x.body.slice=="allocate"}
  names=xs.filter_map do |x|
    if Prism::DefNode===x && !x.receiver && x.name==:fail
      "returns"
    elsif Prism::CallNode===x && %i[attr_reader attr_accessor define_method].include?(x.name) &&
        x.arguments.arguments.first.unescaped=="fail"
      x.block && x.block.body.slice=="raise RuntimeError" ? "raises" : "returns"
    end
  end
  raise if names.size>1
  scope=Module.new
  scope.module_eval(src)
  k=scope.const_get(:Subject,false)
  samples=[true,false].map do |ok|
    begin
      k.new(ok).label.nil? ? "nil" : "written"
    rescue RuntimeError
      "raised"
    end
  end
  samples<<"nil" if k.respond_to?(:blank) && k.blank.label.nil?
  {src:,allocate:!!skip,failedGuard:guarded,failReturns:names.include?("returns"),samples:}
end
File.write(out,JSON.generate(inputs))
p inputs.map{|x|x[:samples]}.tally
