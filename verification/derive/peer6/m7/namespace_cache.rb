require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
lib=ARGV.fetch(3)
pins={
"nokogiri-1.19.5/lib/nokogiri/xml/node.rb"=>"ea82b2151c439c42b31a802ff7ca37a19efaf9d48ee1f0721894608d351a44f9",
"nokogiri-1.19.5/lib/nokogiri/xml/document.rb"=>"99c75b8e87fde68a0c786ba5215c8a877d7edf219c7aedd5fb0197b6761a1291",
"nokogiri-1.19.5/lib/nokogiri/xml/document_fragment.rb"=>"85af4ecb5d87eb206cc25236b351de22d5c61c136f0aeb131f946d332f37b5c5",
"actiontext/lib/action_text.rb"=>"19313aa760cd4b485c51529ac81d15d92e941d956b0e4e6d59583d1cdd2a124d",
"actiontext/lib/action_text/version.rb"=>"e9daed906c47975248cb5cd708379ea90dd65f4ee06637150cb9d94381fb5938",
"actiontext/lib/action_text/engine.rb"=>"14bd54451ae14b56f90474523fdaa62b8ea735b103fa692aec08a9d577786009",
"actiontext/lib/action_text/gem_version.rb"=>"fd24e94e5510d5688e9affa58397ca8e2f927b01f89aa15586b13a7530dfb4f6",
"actiontext/lib/action_text/deprecator.rb"=>"1345020d2dea9f694d1102d1a637a91cd705acb740f3a7433c7a9fe4c7987b93",
"railties/lib/rails/engine.rb"=>"715d6fbe48cb80281dffe001bc77b1cd82724e19a0bd88b265183487d5bad1b1",
"railties/lib/rails/paths.rb"=>"6837910d4932e1aaf487fdd5654d384f94e513a477db50ea41f07310d02db19f",
"actionpack/lib/action_dispatch/routing/route_set.rb"=>"462a5e646691f707c209c2a14ac789cf8ce5fc94b6ef86144f149e0b24beb747",
"nokogiri-1.19.5/lib/nokogiri/html4/document.rb"=>"e79f4151a45b86909b73d5ccbf6ed1c75862b6076d40241d0fdcd05ddb10faef",
"nokogiri-1.19.5/lib/nokogiri/html4/document_fragment.rb"=>"e5ccfc0d627197786347c5a503236f2433ec2713c1437779d6a553c59605aec0",
"nokogiri-1.19.5/lib/nokogiri/html5/document.rb"=>"eeae655c807a70e2b38dd154481788da4557cc7c48b366186b2675267dff0959",
"nokogiri-1.19.5/lib/nokogiri/html5/document_fragment.rb"=>"bd713c6d580ef01a4f9a315f551a1a04f641fd9cf25f94d8bfb7ac5c9acbca5f",
}
pins.each{|file,sha|pin("#{lib}/#{file}",sha)}
lock=File.read("#{app}/Gemfile.lock")
raise unless lock.include?("revision: 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7") && lock.include?("nokogiri (1.19.5)")
a=JSON.parse(pin("#{prior}/decoded.json","c2ec98caa2bd5952800255f241b13d2e3ac63cc56ee5e5643a4b800c3cc7176e"))
e,d=JSON.parse(pin("#{prior}/certificate.json","6c9fcae854f9ddd9d5146e23d6ba51a924b2fe083e341faacdaef34f8d5849b8"))
raise unless e==d
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"NamespaceCache.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
docs=log.lines.grep(/^\(singleton/).map(&:strip)
raise unless docs.size==2
rules={20=>["::ActiveSupport::Deprecation",1001],21=>["::Gem::Version",1001],
  22=>[docs.first,1002],23=>[docs.last,1002],24=>["::Array[::String]",1003],
  25=>["singleton(::ActionText::Engine)",1003],26=>["bool",1004],27=>["::Module",1003,1004],
  28=>["::String",1003],29=>["true",1003],30=>["::Gem::Version",21]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"standard constructors and unmodified memoization",
  1002=>"HTML5 availability selects Document and DocumentFragment, cache absent or typed",
  1003=>"isolate_namespace captured Engine, no overrides; standard paths, generated route modules and names",
  1004=>"boolean path helper flag, default true; actual Ruby truthiness accepts a broader domain"},
  withdrawal:"library-origin only; invalidate on lock, cache, class, dispatch or namespace changes"}))
apply_overlay(prior,out,a,e,d,rules)
File.write("#{out}/sig/namespace_dependencies.rbs",<<~RBS,mode:"wx")
  class ::ActionText::Engine < ::Rails::Engine
  end
  module ::Nokogiri
    module XML
      class Node
      end
      class Document < ::Nokogiri::XML::Node
      end
      class DocumentFragment < ::Nokogiri::XML::Node
      end
    end
    module HTML4
      class Document < ::Nokogiri::XML::Document
      end
      class DocumentFragment < ::Nokogiri::XML::DocumentFragment
      end
    end
    module HTML5
      class Document < ::Nokogiri::HTML4::Document
      end
      class DocumentFragment < ::Nokogiri::HTML4::DocumentFragment
      end
    end
  end
RBS
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
names=env.class_decls.keys.map(&:to_s)
rules.values.each do |ty,*|
  ty.scan(/::[A-Z]\w*(?:::[A-Z]\w*)*/).each{|name|raise name unless names.include?(name)}
end
