require "json"
require "digest"
app,dir,mode=ARGV
def sha(path) = Digest::SHA256.file(path).hexdigest
source="#{app}/app/models/search_parser.rb"
raise unless sha(source)=="41776fcfc7dc278a3aa6498b2a02c78c45afebc5b7ca8f46edf84f95af1f0b2e"
raise unless File.read("#{app}/Gemfile.lock").include?("parslet (2.0.0) sha256=d45130695d39b43d7e6a91f4d2ec66b388a8d822bae38de9b4de9a5fbde1f606")
raise unless sha("#{dir}/flow.json")=="e4d93e1d506667f67a68b30ab9da86f51c104d5dc0e3ba91a3b0c335f54a95ce"
fields=JSON.load_file("#{dir}/flow.json")
f=fields.find{|row|row["name"]=="parse_tree" && row["owner"]=="::Search"}
raise unless f["writes"].one? && sha("#{app}/#{f["path"]}")==f["sha"]
w=f["writes"].first
raise unless w["init"] && w["rhs"].split.join(" ")=="if params[:q].present? SearchParser.new.parse(params[:q]) else [] end"
if !mode
  w.merge!("kind"=>"parser","source"=>sha(source),"deps"=>%w[parslet2 text stableTree grammar])
  File.write("#{dir}/parser.json",JSON.pretty_generate(fields))
  exit
end
ARGV.replace([dir])
require_relative "lb_setter_read"
leaf="::Hash[::Symbol, ::Parslet::Slice]"
quoted="::Hash[::Symbol, ::Array[#{leaf}]]"
nested="::Hash[::Symbol, #{leaf} | #{quoted}]"
want=members("#{dir}/flow.rbs").merge(%w[::Search parse_tree]=>"() -> ::Array[#{leaf} | #{quoted} | #{nested}]")
got=members("#{dir}/parser.rbs")
raise (got.to_a-want.to_a).inspect unless got==want && got.size==30
# Synthetic dependency for isolated grammar tests only.
class FetchIanaTldsJob
  def self.tlds = %w[com org net]
end
require File.expand_path(source)
def fits(t,v)
  case t
  when RBS::Types::Union then t.types.any?{|a|fits(a,v)}
  when RBS::Types::ClassInstance
    case t.name.name
    when :Array then Array===v && v.all?{|x|fits(t.args.first,x)}
    when :Hash then Hash===v && v.all?{|k,x|fits(t.args.first,k) && fits(t.args.last,x)}
    when :Symbol then Symbol===v
    when :Slice then Parslet::Slice===v
    else raise t.to_s
    end
  else raise t.to_s
  end
end
rt=RBS::Parser.parse_method_type(got.fetch(%w[::Search parse_tree])).type.return_type
samples=['cat','hi','a','cat dog','"one two"','title:"one two"','title:cat','-tag:ruby',
         'domain:example.com','@user','https://example.com','tag:c++','commenter:b','submitter:a','!']
trees=samples.map{|x|SearchParser.new.parse(x)}
raise unless [[],*trees].all?{|v|fits(rt,v)}
raise if fits(rt,[{title:{quoted:[{term:123}]}}])
p [got.size,trees.size]
