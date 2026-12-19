require "test_helper"
include Sigfactory
cs=Contracts.shipped.select{|c|c.name.start_with?("activerecord/record_presence:")}
raise unless cs.size==2
[nil,"blank?","present?"].each do |change|
  Dir.mktmpdir do |dir|
    Dir.children(Shop::DIR).reject{|x|%w[sig .sigfactory].include?(x)}.each{|x|FileUtils.cp_r(File.join(Shop::DIR,x),dir)}
    out,status=Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","db:schema:load",chdir:dir,unsetenv_others:true)
    raise out unless status.success?
    Probe.write(dir,"config/initializers/change.rb","ActiveSupport.on_load(:active_record) { ActiveRecord::Core.class_eval { def #{change} = :other } }") if change
    declared=Declarations.read(dir,[])
    facts=Workspace.new(dir,contracts:cs).fresh_facts(declared,libraries:true)
    p [change,Contracts.standing(cs,facts.bodies).map{|x|[x.contract.name,x.stands?]}]
    files=Signatures.of(facts,declared,[],cs)
    core=files.fetch("active_record/core.rbs")
    {"present?"=>"true","blank?"=>"false"}.each do |name,literal|
      rows=core.lines.select{|line|line.start_with?("  def #{name}:")}
      expected=name==change ? "untyped" : literal
      raise rows.inspect unless rows.one? && rows.first.strip.end_with?(" -> "+expected)
    end
  end
end
