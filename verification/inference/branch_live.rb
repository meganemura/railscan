# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "branch_reader"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  src = <<~APP
    class ContactCard
      include ActiveModel::Validations
      attr_reader :label
      def label=(candidate)
        if candidate
          @label = candidate
        else
          errors.add(:label, "missing")
        end
      end
      def display
        label&.upcase
      end
      def submit
        self.label = "web"
      end
    end
  APP
  src = src.sub("if candidate","if ::String === candidate") if ENV["GUARDED"]
  path = "app/models/contact_card.rb"
  File.write(File.join(root,path),src)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  file = File.join(root,"sig/sigfactory/contact_card.rbs")
  raw = File.read(file)
  puts JSON.generate(raw:)
  project = Shop.project(root)
  paths = [path]
  project.returning_nil(true)
  raise unless project.without_nil(paths).empty?
  puts JSON.generate(calls:project.calls(paths).map(&:to_h),results:project.results(paths).map(&:to_h),
    diagnostics:project.diagnostics(paths).map { |d,_| [d.line,d.message] },failed:project.failed.keys)
  runner = <<~APP
    require #{File.join(__dir__,"branch_reader.rb").inspect}
    path = File.expand_path(#{path.inspect})
    src = File.read(path)
    digest = Digest::SHA256.hexdigest(src)
    boot = Digest::SHA256.file(".sigfactory/facts.json").hexdigest
    receiver = ContactCard.new.errors
    add = receiver.method(:add)
    target = "::" + add.owner.name + "#add"
    raise unless target == "::ActiveModel::Errors#add" && receiver.instance_of?(ActiveModel::Errors)
    raise unless ActiveModel::Error === ContactCard.new.public_send(:label=,nil)
    hit = {"site"=>[path,digest,{"line"=>8,"column"=>6},{"line"=>8,"column"=>src.lines[7].chomp.bytesize},"add"],
      "candidates"=>[target],"dependencies"=>["body:"+target,"receiver:errors"],"hold"=>[]}
    ledger = {"boot"=>boot,"rows"=>[hit]}
    entry = {"active"=>true,"id"=>Digest::SHA256.file(add.source_location.first).hexdigest,
      "signatures"=>["(untyped, untyped) -> ::ActiveModel::Error"]}
    contracts = {"boot"=>boot,"methods"=>{target=>entry}}
    row = BranchLedger.derive(src,path,boot,ledger,contracts).fetch(0)
    index = row.slice(:boot,:owner,:source,:field).merge(writes_complete:true,calls_complete:true,
      writes:[src.index("@label")],entries:%w[web nil],calls:{})
    index[:calls]["web"] = {boot:boot,type:"::String",target:["::ContactCard",:label=],proof:"submit literal"}
    index[:calls]["nil"] = {boot:boot,type:"::NilClass",target:["::ContactCard",:label=],proof:"rejected empty input"}
    if #{!!ENV["GUARDED"]}
      fn = Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode).first
      test = String.method(:===)
      raise unless test.owner == Module && test.source_location.nil?
      core = {type:"::String",boot:boot,owner:test.owner.name,standard:true,id:RUBY_DESCRIPTION}
      index[:calls_complete] = false
      raise if BranchReader.derive(ContactCard,path,row,index,boot)
      index[:guard] = BranchWriter.guard(fn,row,core) or raise
      o = ContactCard.new
      raise unless o.label.nil? && o.display.nil?
      raise unless ActiveModel::Error === o.public_send(:label=,123) && o.label.nil?
      o.label = "first"
      raise unless ActiveModel::Error === o.public_send(:label=,123) && o.label == "first"
    end
    stored = BranchReader.derive(ContactCard,path,row,index,boot) or raise
    puts JSON.generate(stored)
  APP
  calls = project.calls(paths)
  {"add"=>"::ActiveModel::Errors#add","errors"=>"::ActiveModel::Validations#errors",
   "label="=>"::ContactCard#label=","label"=>"::ContactCard#label"}.each do |name,target|
    hits = calls.select { _1.name.to_s == name }
    raise name unless hits.one? && hits.first.reached == [target]
  end
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  evidence = JSON.parse(output.lines.last)
  puts JSON.generate(evidence:)
  domain = evidence.dig("stored","type")
  raise unless domain == "(::String | nil)"
  writer = evidence.dig("stored","row","signature").sub("[Input]",ENV["GUARDED"] ? "[Input]" : "[Input < #{domain}]").sub(" -> "," ?{ (?) -> untyped } -> ")
  candidate = raw.sub(/  def label=: .*$/,"  def label=: #{writer}")
    .sub(/(  def label: .* -> )untyped$/) { "  @label: #{domain}\n"+$1+domain }
  if ENV["GUARDED"]
    if ENV["NATIVE"]
      raise raw unless raw.match?(/@label: (?:::String \| nil|\(::String \| nil\)|::String\?)$/) &&
        raw.match?(/def label: .* -> (?:\(::String \| nil\)|::String\?)$/)
      candidate = raw
    else
      raise unless raw.include?("@label: ::String\n") && raw.match?(/def label: .* -> ::String$/)
      candidate = raw.sub("@label: ::String\n","@label: #{domain}\n")
        .sub(/(  def label: .* -> )::String$/) { $1+domain }
      raise unless candidate.include?("@label: #{domain}") && candidate.match?(/def label: .* -> \(::String \| nil\)$/)
    end
  end
  2.times do |iteration|
    File.write(file,candidate)
    project = Shop.project(root)
    project.returning_nil(true)
    raise unless project.without_nil(paths).empty?
    results = project.results(paths).map(&:to_h)
    diagnostics = project.diagnostics(paths).map { |d,_| [d.line,d.message] }
    puts JSON.generate(iteration:,candidate:,results:,diagnostics:,calls:project.calls(paths).map(&:to_h),failed:project.failed.keys)
    break unless diagnostics.empty? && project.failed.empty?
    result = results.find { _1[:name].to_s == "display" }.fetch(:body)
    break unless ["(::String | nil)","(nil | ::String)"].include?(result)
    candidate = candidate.sub(/(  def display: .* -> )untyped$/) { $1+domain }
  end
end
