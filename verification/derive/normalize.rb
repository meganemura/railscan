# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
require "open3"

root,source,out,*lost = ARGV
facts = "#{root}/.sigfactory/facts.json"
models = JSON.parse(File.read(facts)).fetch("models")
Dir.mkdir(out)
FileUtils.cp_r(source,"#{out}/sig")
plans = []
models.each do |model|
  name = model.fetch("name")
  next unless name.match?(/\A[A-Z]\w*\z/)
  path = "app/models/#{name.gsub(/([a-z])([A-Z])/,'\1_\2').downcase}.rb"
  next unless File.file?("#{root}/#{path}")
  src = File.read("#{root}/#{path}")
  ast = Prism.parse(src)
  next unless ast.success? && ast.value.statements.body.one?
  cls = ast.value.statements.body.first
  next unless Prism::ClassNode === cls && cls.constant_path.slice == name && cls.body
  cls.body.body.grep(Prism::CallNode).each do |call|
    next unless call.name == :normalizes && !call.receiver && !call.block
    m = /\Anormalizes :(\w+), with: ->\((\w+)\) \{ \2(?:\.(?:strip|downcase|upcase))+ \}\z/.match(call.slice)
    next unless m
    attr = model.fetch("attributes").find { _1["name"] == m[1] }
    next unless attr && attr["type"] == "ActiveModel::Type::String" && attr["reads"] == "::String"
    ops = call.slice.scan(/\.(\w+)/).flatten
    check, status = Open3.capture2("lean","--run","#{__dir__}/Normalize.lean",JSON.generate(ops))
    raise check unless status.success? && JSON.parse(check.lines.last) == true
    key = "#{name}.#{m[1]}"
    plans << {key:key,ops:ops,model:name,column:m[1],path:path,byte:call.location.start_offset,
      source:Digest::SHA256.hexdigest(src),requires:["normalization after string cast","default apply_to_nil false",
        "standard String operations","no DSL override"],active:!lost.include?(key)}
  end
end
plans.select { _1[:active] }.group_by { _1[:model] }.each do |name,entries|
  file = "#{out}/sig/normalize_#{name}.rbs"
  text = "class ::#{name}\n  def self.normalizes: " +
    entries.map { "(:#{_1[:column]}, with: ^(::String) -> ::String) -> void" }.join("\n    | ") + "\n    | ...\nend\n"
  RBS::Parser.parse_signature(text)
  File.open(file,"wx") { _1.write(text) }
end
File.write("#{out}/plans.json",JSON.pretty_generate({verified:false,plans:plans,facts:Digest::SHA256.file(facts).hexdigest}))
