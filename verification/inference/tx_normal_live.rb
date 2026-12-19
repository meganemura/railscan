# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "tx_normal"
source = <<~APP
  class Coupon
    def erase
      transaction { Coupon.where(id: id).delete_all }
    end
    def refresh(flag)
      transaction do
        next false if flag
        Coupon.where(id: id).update_all(percent: 1)
      end
    end
    def cancel(flag)
      transaction do
        raise ActiveRecord::Rollback if flag
        Coupon.where(id: id).delete_all
      end
    end
    def branch(flag)
      transaction do
        next :skipped unless flag
        Coupon.where(id: id).delete_all
      end
    end
    def external(raw)
      transaction do
        next raw if raw
        Coupon.where(id: id).delete_all
      end
    end
    def count_or_cancel(flag)
      flag ? erase : cancel(flag)
    end
  end
APP
if ENV["TX_CLIENTS"]
  source = source.sub(/end\n\z/, "  def text_value = external(\"open\")\n  def default_value = external(nil)\nend\n")
end
if ENV["TX_NESTED"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def walking(flag)
      transaction do
        [1].each { |x| next :discard if x }
        next false if flag
        Coupon.where(id: id).delete_all
      end
    end
    def stopping
      transaction do
        [1].each { break :discard }
        Coupon.where(id: id).delete_all
      end
    end
    def leaving(flag)
      transaction do
        [1].each { return "done" if flag }
        Coupon.where(id: id).delete_all
      end
    end
  end
  CODE
end
if ENV["TX_FINAL"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def finished(flag)
      transaction do
        [1,2].each { break :done if flag }
      end
    end
    def skipped
      transaction do
        ["x"].each { next 1 }
      end
    end
  end
  CODE
end
if ENV["TX_JOIN"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def batches(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        if flag
          moved.each { next :ignored if it }
        end
      end
    end
    def transferred(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { |item| next false if item }
      end
    end
  end
  CODE
end
if ENV["TX_YIELD"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def chosen(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { break it }
      end
    end
    def picked(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { |record| return record }
      end
    end
  end
  CODE
end
if ENV["TX_ATTRIBUTE"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def rate(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { break it.percent }
      end
    end
    def expiry(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { |record| return record.expires_on }
      end
    end
    def custom_code(flag)
      transaction do
        moved = flag ? Coupon.where(id: id).to_a : []
        moved.each { break it.code }
      end
    end
  end
  CODE
end
if ENV["TX_FIELD"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def store_rate(flag)
      @selection = rate(flag)
    end
    def store_choice(flag)
      @selection = chosen(flag)
    end
    def selection
      @selection
    end
    def store_unresolved(flag)
      @pending = rate(flag)
    end
    def replace_pending(raw)
      @pending = raw
    end
    def pending
      @pending
    end
  end
  CODE
end
if ENV["TX_POST"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def remember(raw)
      replace_pending(raw)
      pending
    end
    def record_rate(flag)
      store_unresolved(flag)
      pending
    end
    def record_text
      replace_pending("draft")
      pending
    end
    def stale(raw)
      replace_pending(raw)
      store_unresolved(true)
      pending
    end
  end
  CODE
end
if ENV["TX_CONSUMERS"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def use_text = record_text
    def use_rate = record_rate(true)
    def use_stale = stale("ignored")
    def use_number = remember(7)
  end
  CODE
end
if ENV["TX_MULTI"]
  source = source.sub(/end\n\z/, <<~'CODE')
    attr_reader :issue_reason, :hits_count, :matches
    def invalidate(reason)
      @issue_reason = reason
      @hits_count = 0
      @matches = selected_model.none
    end
    def selected_model
      percent == 2 ? Coupon : Order
    end
    def explain(raw)
      invalidate(raw)
      issue_reason
    end
    def explain_text
      invalidate("missing")
      issue_reason
    end
    def explain_count(raw)
      invalidate(raw)
      hits_count
    end
    def reason_length = explain_text.size
    def reason_number = explain(1)
    def count_number = explain_count(false)
  end
  CODE
end
if ENV["TX_RECOVER"]
  source = source.sub(/end\n\z/, <<~'CODE')
    attr_reader :buffer
    def perturb
      @buffer = false
    end
    def restore(value)
      perturb
      @buffer = value
      0
    end
    def lost(value)
      @buffer = value
      perturb
      0
    end
    def conditional(value)
      perturb
      @buffer = value if value
      0
    end
    def recover(raw)
      restore(raw)
      buffer
    end
    def read_lost(raw)
      lost(raw)
      buffer
    end
    def read_conditional(raw)
      conditional(raw)
      buffer
    end
    def use_recovered = recover(42)
    def size_recovered = recover("yes").length
  end
  CODE
end
if ENV["TX_ALT_USE"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def overwritten = read_lost(3)
    def maybe_written = read_conditional("ok")
    def missing_write = read_conditional(nil)
  end
  CODE
end
if ENV["TX_LITERAL_USE"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def stored_length = maybe_written.length
  end
  CODE
end
if ENV["TX_UNLESS"]
  source = source.sub(/end\n\z/, <<~'CODE')
    def reset_counter
      @counter = 5
    end
    def keep_default(input)
      reset_counter
      @counter = input unless input
      :done
    end
    attr_reader :counter
    def resolve_counter(value)
      keep_default(value)
      counter
    end
    def zero_counter = resolve_counter(0)
    def absent_counter = resolve_counter(nil)
    def bump_counter = zero_counter.succ
  end
  CODE
end
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/coupon.rb"
  file = File.join(root,path)
  File.open(file,"a") { _1.puts source }
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  dir = File.join(root,"sig/sigfactory")
  rbs = File.join(dir,"coupon.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  snapshot = lambda do
    pjt = Shop.project(root)
    pjt.returning_nil(true)
    {calls:pjt.calls([path]).map(&:to_h),results:pjt.results([path]).map(&:to_h),
     diagnostics:pjt.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:pjt.failed.keys}
  end
  before = snapshot.call
  puts JSON.generate(boot:,source:File.read(file),raw:File.read(rbs),before:)
  relation = File.join(dir,"active_record/relation.rbs")
  text = File.read(relation)
  %w[delete_all update_all].each do |name|
    text.sub!(/(def #{name}: .* -> )untyped$/) { $1+"::Integer" } or raise
  end
  File.write(relation,text)
  if ENV["TX_JOIN"]
    raw = File.read(rbs)
    raw.sub!(/(class ::Coupon::ActiveRecord_Relation .*?def to_a: [^\n]* -> )untyped$/m) { $1+"::Array[::Coupon]" } or raise
    File.write(rbs,raw)
  end
  mid = snapshot.call

  puts JSON.generate(mid:)
  contracts = %w[delete_all update_all].to_h { ["::ActiveRecord::Relation##{_1}","::Integer"] }
  contracts["::Coupon::ActiveRecord_Relation#to_a"] = "::Array[::Coupon]" if ENV["TX_JOIN"]
  contracts[:readers] = TxNormal.projections(File.read(rbs),"::Coupon") if ENV["TX_ATTRIBUTE"]
  if ENV["TX_CAST"]
    require_relative "tx_cast"
    probe = <<~'APP'
      t = Coupon.type_for_attribute("code")
      methods = [t.method(:deserialize),t.method(:cast),t.method(:cast).super_method,t.method(:cast_value)]
      file,line = methods[1].source_location
      puts "CAST " + JSON.generate(type:t.class.name,owners:methods.map { _1.owner.name },
        column:Coupon.columns_hash.fetch("code").type,line:,sha:Digest::SHA256.file(file).hexdigest)
    APP
    log,result = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",probe,chdir:root,unsetenv_others:true)
    raise log unless result.success?
    obs = JSON.parse(log.lines.grep(/^CAST /).fetch(0).delete_prefix("CAST "),symbolize_names:true)
    fact = TxCast.derive(File.read(File.join(root,"app/models/upcase_string.rb")),obs) or raise obs.inspect
    raise if contracts[:readers].key?("::Coupon#code")
    contracts[:readers]["::Coupon#code"] = fact
  end
  proof = TxNormal.analyze(File.read(file),"Coupon",mid[:calls],contracts,boot,polymorphic:ENV["TX_POLY"] == "1",identity:ENV["TX_IDENTITY"] == "1",fields:!ENV["TX_NO_FIELDS"],post:ENV["TX_EFFECT"] == "1")
  if ENV["TX_PROJECT"]
    require_relative "write_effect"
    additions = WriteEffect.project(File.read(file),"Coupon",mid[:calls],boot)
    additions.each do |name,item|
      matches = mid[:results].select { _1[:name].to_s == name.to_s }
      next unless matches.one? && matches.first[:body].to_s == "untyped"
      raise if proof.key?(name)
      proof[name] = item
    end
  end
  if ENV["TX_TRANSFER"]
    require_relative "write_recovery"
    WriteRecovery.derive(File.read(file),"Coupon",mid[:calls],boot,join:ENV["TX_ALTS"] == "1").each do |name,item|
      next if proof.key?(name)
      matches = mid[:results].select { _1[:name].to_s == name.to_s }
      next unless matches.one? && matches.first[:body].to_s == "untyped"
      proof[name] = item
    end
  end
  if ENV["TX_LITERAL"]
    require_relative "literal_effect"
    LiteralEffect.derive(File.read(file),"Coupon",mid[:calls],boot).each do |name,item|
      next if proof.key?(name)
      call = item[:edge][:target].split("#").last.to_sym
      next unless proof.fetch(call).fetch(:normal).size > 1
      proof[name] = item.merge(boot:,deps:[item[:edge]],parameter:nil)
    end
  end
  candidate = File.read(rbs)
  proof.each do |name,row|
    if (field = row[:deps].first[:field])
      candidate.sub!(/^class ::Coupon < .*$/) { $&+"\n  #{field}: ("+row[:normal].join(" | ")+")" } or raise
    end
    if (param = row[:parameter])
      candidate.sub!(/(def #{name}: )\(untyped #{param}\)/) { $1+"[Result] (Result #{param})" } or raise
    end
    candidate.sub!(/(def #{name}: .* -> )untyped$/) { $1+"("+row[:normal].join(" | ")+")" } or raise
  end
  if ENV["TX_SPLIT"]
    require_relative "literal_effect"
    sites = LiteralEffect.derive(File.read(file),"Coupon",mid[:calls],boot)
    LiteralEffect.specialize(candidate,proof,sites)
  end
  File.write(rbs,candidate)

  after = snapshot.call
  puts JSON.generate(proof:,candidate:,after:)
  raise unless after[:failed].empty? && before[:diagnostics] == after[:diagnostics]
  runner = <<~APP
    row = Coupon.new
    if row.respond_to?(:walking)
      raise unless [row.walking(true),row.walking(false),row.stopping,row.leaving(true),row.leaving(false)] == [false,0,0,"done",0]
    end
    if row.respond_to?(:finished)
      raise unless [row.finished(true),row.finished(false),row.skipped] == [:done,[1,2],["x"]]
    end
    if row.respond_to?(:batches)
      raise unless [row.batches(true),row.batches(false),row.transferred(true),row.transferred(false)] == [[],nil,[],[]]
    end
    if row.respond_to?(:chosen)
      saved = Coupon.create!(code: "batch",percent: 1)
      raise unless saved.chosen(true) == saved && saved.picked(true) == saved
      raise unless saved.chosen(false) == [] && saved.picked(false) == []
    end
    if row.respond_to?(:rate)
      stored = Coupon.create!(code: "attr",percent: 2)
      raise unless stored.rate(true) == 2 && stored.expiry(true).nil? && stored.custom_code(true) == "ATTR"
      if #{ENV["TX_DISPATCH"] == "1"}
        sample = Coupon.where(id: stored.id).to_a.fetch(0)
        observations = [:percent,:expires_on,:code].map do |name|
          reader = sample.method(name)
          {name:,owner:reader.owner.name,original:reader.original_name,source:reader.source_location,
           receiver:sample.class.name,loaded:sample.persisted?,result:reader.call.class.name}
        end
        puts "TX_DISPATCH " + JSON.generate(observations)
      end
      stored.update!(expires_on: Date.today)
      raise unless stored.expiry(true) == Date.today && stored.rate(false) == []
    end
    if row.respond_to?(:selection)
      raise unless stored.selection.nil?
      stored.store_rate(true)
      raise unless stored.selection == 2
      stored.store_choice(true)
      raise unless stored.selection == stored
      raise unless stored.replace_pending("raw") == "raw"
      raise unless stored.pending == "raw"
    end
    if row.respond_to?(:remember)
      raise unless stored.remember(false) == false && stored.record_rate(true) == 2
      raise unless stored.record_text == "draft" && stored.stale("draft") == 2
    end
    if row.respond_to?(:use_text)
      raise unless [stored.use_text,stored.use_rate,stored.use_stale,stored.use_number] == ["draft",2,2,7]
    end
    if row.respond_to?(:explain)
      raise unless [stored.reason_length,stored.reason_number,stored.count_number] == [7,1,0]
      raise unless stored.issue_reason == false && stored.matches.klass == Coupon
      raise unless row.explain(nil).nil? && row.matches.klass == Order
    end
    if row.respond_to?(:recover)
      raise unless row.recover(nil).nil? && row.recover(false) == false
      raise unless row.use_recovered == 42 && row.size_recovered == 3
      raise unless row.read_lost(42) == false && row.read_conditional(nil) == false
    end
    if row.respond_to?(:overwritten)
      raise unless [row.overwritten,row.maybe_written,row.missing_write] == [false,"ok",false]
    end
    raise unless row.stored_length == 2 if row.respond_to?(:stored_length)
    if row.respond_to?(:resolve_counter)
      raise unless [row.zero_counter,row.absent_counter,row.bump_counter,row.resolve_counter(false)] == [5,nil,6,false]
    end
    raise unless row.id.nil?

    values = [row.erase,row.refresh(true),row.refresh(false),row.cancel(true),row.cancel(false),
              row.branch(false),row.branch(true),row.external("open"),row.count_or_cancel(false)]
    raise values.inspect unless values == [0,false,0,nil,0,:skipped,0,"open",0]
  APP
  log,result = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise log unless result.success?
  if ENV["TX_DISPATCH"]
    observed = log.lines.grep(/^TX_DISPATCH /)
    raise unless observed.one?
    puts observed.first
  end
end
