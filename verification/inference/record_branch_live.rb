# frozen_string_literal: true
require_relative "guard_copy"
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
source = <<~APP
  class Packing
    def latest
      order = Order.first
      return false if order.blank?
      pack(order)
    end
    def oldest
      order = Order.last
      return pack(order) if order.present?
      false
    end
    def pack(order)
      @wrapped = order.gift_wrap?
    end
    private :pack
    attr_reader :wrapped
  end
APP
if ENV["COPY"]
  source = source.gsub(/^( +)order = (Order\.\w+)$/) { "#{$1}order = #{$2}\n#{$1}copy = order" }.gsub(/^(.*?)pack\(order\)(.*)$/) { $1.include?("def ") ? $& : "#{$1}pack(copy)#{$2}" }
end
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  path = "app/models/packing.rb"
  File.write(File.join(root,path),source)
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  dir = File.join(root,"sig/sigfactory")
  file = File.join(dir,"packing.rbs")
  boot = Digest::SHA256.file(File.join(root,".sigfactory/facts.json")).hexdigest
  raw = File.read(file)
  puts JSON.generate(raw:,boot:)
  snapshot = lambda do
    project = Shop.project(root)
    project.returning_nil(true)
    {results:project.results([path]).map(&:to_h),calls:project.calls([path]).map(&:to_h),
      diagnostics:project.diagnostics([path]).map { |d,_| [d.line,d.message] },failed:project.failed.keys}
  end
  before = snapshot.call
  puts JSON.generate(before)
  Dir.glob("#{dir}/**/*.rbs").each do |f|
    lines = File.readlines(f).grep(/def (?:present\?|blank\?|gift_wrap\?|self\.(?:first|last)):/)
    puts JSON.generate(file:f.delete_prefix(dir),lines:) if lines.any? && f.match?(/order\.rbs|core\.rbs|nil_class\.rbs/)
  end
  if ENV["NORMALIZE"]
    values = {}
    hashes = {}
    {"active_record/core"=>"::ActiveRecord::Core","nil_class"=>"::NilClass"}.each do |name,owner|
      data = File.read(File.join(dir,"#{name}.rbs"))
      hashes[owner] = Digest::SHA256.hexdigest(data)
      data.scan(/^  def (present\?|blank\?): \(\) -> (true|false)$/) { |method,value| values["#{owner}##{method}"] = value }
    end
    proof = GuardCopy.normalize(source,boot,before[:calls],{boot:,values:,hashes:}) or raise
    puts JSON.generate(proof:)
    File.write(File.join(root,path),proof[:text])
    status,out,err = Shop.sigfactory(root,"rbs")
    raise out+err unless status.zero?
    generated = File.read(file)
    candidate = generated.sub("@wrapped: bool\n","@wrapped: bool?\n").sub(/(def wrapped: .* -> )bool$/) { $1+"bool?" }
    File.write(file,candidate)
    puts JSON.generate(candidate:,generated:,normalized:snapshot.call)
    File.write(File.join(root,path),source)
    puts JSON.generate(original:snapshot.call)
    retained = candidate.sub("pack: (::Order order)", "pack: (::Order | nil order)")
    File.write(file,retained)
    puts JSON.generate(retained:,partial:snapshot.call)
    File.write(file,raw)
    puts JSON.generate(restored:snapshot.call)
  end
end
