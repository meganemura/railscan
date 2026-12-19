require_relative "forward_catalog"
root,app,memory,out=ARGV
lock=File.read("#{app}/Gemfile.lock")
raise unless lock.include?("rails-html-sanitizer (1.7.2)") &&
  lock.include?("revision: 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
dir=Gem::Specification.find_by_name("rails-html-sanitizer","1.7.2").full_gem_path
pin("#{dir}/lib/rails-html-sanitizer.rb","bbf83c26330f04f8802206d481c125bfb7b02b8cd233fca737cb71ab7ff7de07")
pin("#{dir}/lib/rails/html/sanitizer.rb","b0558df8d623cf4a2af0e8b20b1d190de0ab6f9589b466973d950ad8be97dc65")
pin(memory,"17e14d79e018ddb1341fe3ccd87e61f0f1de17fd7b670a66286f58e0552c8dcc")
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
[["rails","Html","module ::Rails::Html = ::Rails::HTML","306a68ca1aac3e6ccc26562f3e6873b7a8c8f27c0630657cdc6494370d435db1"],
 ["rails/html","FullSanitizer","class ::Rails::HTML::FullSanitizer = ::Rails::HTML4::FullSanitizer","033d4034ae7338914151eaad20bdac25d82e89be14d449bc796aa01a78f5c454"]].each do |base,key,decl,sha|
  file="#{out}/sig/#{base}.rbs"
  src=pin(file,sha)
  raise unless src.sub!("  #{key}: untyped\n","")
  File.binwrite(file,src+"\n"+decl+"\n")
end
File.write("#{out}/sig/cache_input.rbs",<<~RBS,mode:"wx")
  module ::ActiveSupport::Cache
  end
  class ::ActiveSupport::Cache::Store
  end
  class ::ActiveSupport::Cache::MemoryStore < ::ActiveSupport::Cache::Store
    def initialize: () -> void
  end
RBS
b,map=builder(out)
names=["::Rails::Html::FullSanitizer","::ActiveSupport::Cache::MemoryStore"]
actual=names.map do |s|
  parts=s.delete_prefix("::").split("::")
  id=parts.reduce("") do |ns,part|
    b.env.normalize_module_name!(RBS::TypeName.parse("#{ns}::#{part}"))
  end
  target=b.env.normalize_module_name(id)
  p [target.to_s,b.build_singleton(target).methods.fetch(:new).method_types.map(&:to_s)]
  target.to_s
end
raise unless actual==["::Rails::HTML4::FullSanitizer",names.last]
File.write("#{out}/resolved.json",JSON.generate(names.zip(actual).to_h))
