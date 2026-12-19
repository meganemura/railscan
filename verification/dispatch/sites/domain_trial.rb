# Replay only reviewed method bodies and example prefixes in memory.
require "active_record"
require "active_support/core_ext/string/starts_ends_with"
require "factory_bot"
require "typeid"
require "digest"
require "json"
root = ARGV.fetch(0)
mode = ARGV.fetch(1)
rename = ARGV.fetch(2) == "rename"
def reviewed(root,file,hash)
  src = File.binread(File.join(root,file))
  raise file unless Digest::SHA1.hexdigest("blob #{src.bytesize}\0#{src}") == hash
  src
end

schema = reviewed(root,"db/schema.rb","0cef7039e8a31b854f2a4f96a19dd1b147853131")
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  %w[domains origins].each do |table|
    instance_eval(schema[/^  create_table "#{table}".*?^  end$/m])
  end
  create_table(:stories) { |t| t.integer :domain_id; t.integer :origin_id; t.string :url; t.timestamps }
end
Object.class_eval(reviewed(root,"app/models/application_record.rb","e278ac02ba74ddd4af785cae034b743b93fc5469"))
class Story < ApplicationRecord
  belongs_to :origin, counter_cache:true
  belongs_to :domain
end
{
  "extras/utils.rb"=>"770c1931af4dd5b63bbe88eaca9dbeede0e081c2",
  "app/models/concerns/token.rb"=>"395fc55ca43cf9c0046639ba593b985973612808",
  "app/models/origin.rb"=>"fa3ff75962b22edbd4ed67e0042968b7869f12b4",
  "app/models/domain.rb"=>"2883c846e8bfc0307510199de7b6a8a066475130",
  "spec/factories/domain.rb"=>"ea3e0184c969f394175552ca1d694162e5bd105d"
}.each do |path,hash|
  src = reviewed(root,path,hash)
  src = src.gsub("find_or_create_origin","resolve_origin_probe") if rename && path == "app/models/domain.rb"
  if rename && mode == "partial" && path == "app/models/domain.rb"
    src = src.sub("origin = resolve_origin_probe(story.url)", "origin = find_or_create_origin(story.url)")
  end
  Object.class_eval(src,path,1)
end
if mode == "finder"
  require_relative "finder"
  exit
end
spec = reviewed(root,"spec/models/domain_spec.rb","75630b976eee86ce7509702e2175fe6d1900b622")
if %w[old new].include?(mode)
  selector = {"old"=>:find_or_create_origin,"new"=>:resolve_origin_probe}.fetch(mode)
  FactoryBot.modify do
    factory :domain do
      after(:create) { |obj| obj.define_singleton_method(selector) { |_| :other } }
    end
  end
end
# Two loaders, byte-identical input, one lexical refinement.
module Alternate
  refine Domain do
    def resolve_origin_probe(_) = :other
  end
end
module AlternateLoader
  using Alternate
  def self.run(runner,src,lo)
    [Module.used_refinements,runner.instance_eval(src, "spec/models/domain_spec.rb",lo)]
  end
end
class Runner
  include FactoryBot::Syntax::Methods
  attr_reader :records
  def create(...)
    result = super
    (@records ||= []) << result
    result
  end
end
[[61,67,"[from_github,from_pages]"],[75,79,"[origin]"],[86,90,"[origin]"],[99,99,nil]].each do |lo,hi,expr|
  Domain.transaction do
    src = spec.lines[(lo-1)..(hi-1)].join
    src = src.gsub("find_or_create_origin","resolve_origin_probe") if rename
    runner = Runner.new
    text = src + (expr || "")
    active,result = if mode == "lexical"
      AlternateLoader.run(runner,text,lo)
    else
      [Module.used_refinements,runner.instance_eval(text, "spec/models/domain_spec.rb",lo)]
    end
    values = (expr ? result : [result]).map do |x|
      x == :other ? :other : [x.identifier,x.domain.domain,x.persisted?]
    end
    records = hi == 90 ? runner.records.last(1) : runner.records
    checks = records.map do |obj|
      raise unless obj.instance_of?(Domain) && obj.persisted?
      [:find_or_create_origin,:resolve_origin_probe].map do |name|
        m = Kernel.instance_method(:public_method).bind_call(obj,name)
        m.owner == Domain ? :model : :other
      rescue NameError
        :missing
      end
    end
    puts JSON.generate(scope:active.map { |r| [r.target.name,r.instance_methods(false)] },input:Digest::SHA256.hexdigest(text),checks:,mode:,rename:,lo:,hi:,values:,counts:[Domain.count,Origin.count])
    raise ActiveRecord::Rollback
  end
end
if %w[partial full].include?(mode)
  [0,1,2].product([false,true]).each do |size,edit|
    Domain.transaction do
      domain = FactoryBot.create(:domain,:github_with_selector)
      size.times { |i| Story.create!(domain:,url:"https://github.com/probe#{i}") }
      domain.replacement = "github.com/shared" if edit
      outcome = :ok
      begin
        domain.save!
      rescue NoMethodError => e
        raise unless e.name == :find_or_create_origin && e.receiver.equal?(domain)
        outcome = :missing
      end
      ids = Story.order(:id).pluck(:origin_id)
      raise unless (outcome == :missing) == (rename && mode == "partial" && edit && size > 0)
      if outcome == :ok
        raise unless ids.compact.size == (edit ? size : 0)
      end
      puts JSON.generate(size:,edit:,outcome:,linked:ids.compact.size,origins:Origin.count,
                         persisted:domain.reload.replacement,counts:Origin.pluck(:stories_count))
      raise ActiveRecord::Rollback
    end
  end
end
if %w[partial full].include?(mode)
  # Remaining six spec sends use Domain.create!, not a FactoryBot strategy.
  require "rspec/expectations"
  Runner.include(RSpec::Matchers)
  [[6,14],[18,22]].each do |first,last|
    Domain.transaction do
      part = spec.lines[(first-1)..(last-1)].join
      part = part.gsub("find_or_create_origin","resolve_origin_probe") if rename
      Runner.new.instance_eval(part,"spec/models/domain_spec.rb",first)
      puts JSON.generate(first:,last:,domain:Domain.count,ids:Origin.order(:id).pluck(:identifier))
      raise ActiveRecord::Rollback
    end
  end
  # Exercise only the original method on the reduced association model.
  story = reviewed(root,"app/models/story.rb","1bbbeb10c0a88968d63905a30791996df20ffde9")
  method = story[/^  def set_domain_and_origin\(domain_name\).*?^  end$/m]
  method = method.sub("find_or_create_origin","resolve_origin_probe") if rename && mode == "full"
  Story.class_eval(method,"app/models/story.rb",1086)
  [nil,"github.com","absent.example"].each do |name|
    Domain.transaction do
      FactoryBot.create(:domain,:github_with_selector)
      item = Story.new(url:"https://github.com/probe")
      outcome = :ok
      begin
        item.set_domain_and_origin(name&.dup)
      rescue NoMethodError => e
        raise unless e.name == :find_or_create_origin && e.receiver.equal?(item.domain)
        outcome = :missing
      end
      raise unless (outcome == :missing) == (rename && mode == "partial" && !name.nil?)
      puts JSON.generate(name:,outcome:,domain:item.domain&.domain,origin:item.origin&.identifier)
      raise ActiveRecord::Rollback
    end
  end
end
