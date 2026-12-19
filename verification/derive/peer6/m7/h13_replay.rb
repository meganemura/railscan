# Run from a product checkout using bundle exec ruby -Itest.
require "test_helper"
require "digest"
source=File.read(ARGV.fetch(0))
raise unless Digest::SHA256.hexdigest(source)=="8edb242c761f6bc945699bd3c78b563996dc1545a6ba808fb0835b1967e67625"
klass=Class.new
klass.class_eval(source)
raise unless klass.new.drop_incoming_tuples({}).nil?
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name='probe' }")
  path=File.join(root,"lib/probe.rb")
  File.write(path,"class Probe\n#{source}\nend\n")
  raise unless Shop.sigfactory(root,"init").first==0
  cfg=File.join(root,"config/sigfactory.rb")
  File.write(cfg,"Sigfactory.types_from_bodies = true\n")
  code,_,err=Shop.sigfactory(root,"rbs")
  raise err unless code==0
  rows=JSON.parse(File.read(File.join(root,".sigfactory/results.json"))).fetch("methods")
  raise unless rows.one? && rows.first["name"]=="drop_incoming_tuples"
  p [ENV["SIGFACTORY_CHECKER"],rows.first["type"]]
  raise unless rows.first["type"]==(ARGV.fetch(1)=="hash" ? "::Hash[untyped, untyped]" : nil)
  File.write(path,<<~'APP')
    class Probe
      def bad(x)
        y = x #: String
        y.no_such_thing
      end
    end
  APP
  out=[false,true,true].map do |on|
    File.write(cfg,"Sigfactory.types_from_bodies = #{on}\n")
    status,text,_=Shop.sigfactory(root,"check","--no-baseline")
    raise unless status==1
    text.lines.grep(/\[error\]/)
  end
  raise unless out.uniq.one? && out.first.one? && out.first.first.include?("no_such_thing")
end
