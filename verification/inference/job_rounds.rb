# frozen_string_literal: true

require "sigfactory"
require "json"
require "fileutils"
require "tmpdir"
require "digest"
require "stringio"

# Only the isolated generator process sees this additional constraint.
# A fresh solution is computed on every round, including when evidence
# disappears. The setup never enqueues, executes or deserializes a job.
class EnqueueFlow
  attr_reader :rounds

  def initialize(boot)
    @jobs = boot.fetch("jobs")
    @models = boot.fetch("models")
    @rounds = []
  end

  def decide(calls)
    deliveries = Hash.new { |h,k| h[k] = [] }
    blocked = {}
    calls.each do |c|
      next unless %w[perform_later perform_now perform].include?(c.name)
      owner = c.receiver_type.to_s[/\Asingleton\((::[\w:]+)\)\z/,1]
      unless owner
        @jobs.each_key { blocked[_1] = c.to_h }
        next
      end
      next unless @jobs.key?(owner)
      type = c.arguments.dig(0,1)
      unless c.name == "perform_later" && c.kind == "typed" && !c.spread && c.keywords.empty? && c.arguments.one? &&
             c.reached == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"] && @models.include?(type)
        blocked[owner] = c.to_h
        next
      end
      deliveries[owner] << c.to_h
    end
    results = @jobs.filter_map do |owner,entry|
      next if blocked.key?(owner) || deliveries[owner].empty?
      type = deliveries[owner].map { _1[:arguments].first.last }.uniq.sort.join(" | ")
      Sigfactory::Parameters::Decision.new(owner:,method:"perform",parameter:entry.fetch("parameter"),type:,reason:nil)
    end
    rounds << {deliveries:,blocked:,proposals:results.map(&:to_h)}
    results
  end
end

module JobConstraints
  def decide(methods,calls,names,unchecked: {})
    original = super
    original + FLOW.decide(calls)
  end
end

if $PROGRAM_NAME == __FILE__
  source,boot,out,variant = ARGV
  raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"] && !File.exist?(out)
  data = JSON.parse(File.read(boot))
  if variant.start_with?("components")
    require_relative "job_components"
    FLOW = ForwardingJobs.new(data,source)
  else
    FLOW = EnqueueFlow.new(data)
  end
  Sigfactory::Parameters.singleton_class.prepend(JobConstraints) unless variant.start_with?("baseline")
  Dir.mkdir(out)
  Dir.mktmpdir do |root|
    %w[app test bin db vendor config Gemfile Gemfile.lock Steepfile Rakefile].each do |name|
      FileUtils.cp_r(File.join(source,name),root)
    end
    if variant.end_with?("unknown")
      File.write("#{root}/app/services/unresolved_input.rb","class UnresolvedInput; def deliver(value) = DispatchJob.perform_later(value); end\n")
    end
    data["jobs"].each_value { |r| raise unless Digest::SHA256.file("#{root}/#{r['file']}").hexdigest == r["sha"] }
    raise unless Sigfactory::CLI.new(root:,stdout:StringIO.new).run(["rbs"]).zero?
    rows = JSON.parse(File.read("#{root}/.sigfactory/results.json"))
    FileUtils.cp_r("#{root}/sig/sigfactory","#{out}/sig")
    FileUtils.cp("#{root}/.sigfactory/facts.json","#{out}/facts.json")
    info = {boot:data,verified:false,variant:,rounds:FLOW.rounds,rows:,
      requires:["successful stock GlobalID resolution retains nominal model, stable dispatch and serialization",
                "all queue producers including external, old payloads, direct calls, callbacks and retries satisfy the recorded domain",
                "no competing custom serializers or intervening changes; otherwise revoke and rebuild"],
      sources: Dir.glob("app/**/*.rb",base:root).to_h { [_1,Digest::SHA256.file("#{root}/#{_1}").hexdigest] }}
    File.write("#{out}/jobs.json",JSON.pretty_generate(info))
    p FLOW.rounds.map { _1[:proposals].map { |r| r[:owner] } }
    p rows["methods"].select { _1["name"] == "perform" }.map { _1.values_at("owner","type") }
  end
end
