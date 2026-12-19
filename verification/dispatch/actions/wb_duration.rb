require_relative "wb_phase"
require "digest"
require "fileutils"
require "json"
require "rbs"
root,full,base,out=ARGV
raise if File.exist?(out)
name="oauth/client_metadata_document"
src="app/models/#{name}.rb"
sha=Digest::SHA256.file(root+"/"+src).hexdigest
raise unless sha=="e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74"
facts=File.read(full+"/facts.json")
raise unless JSON.parse(facts)["inputs"]["files"][src]==sha
text=File.read("#{base}/#{name}.rbs")
duration="::ActiveSupport::Duration"
base_ids=[sha,"Integer#seconds","Float#+ via Duration#coerce","closed deadline writes"]
remain=base_ids+["Duration#-(Float)","Kernel#tap","monotonic_now Float"]
plans={
 "@deadline"=>[duration+"?",base_ids],
 "remaining_time"=>[duration,remain],
 "timeouts"=>["{ open_timeout: (#{duration} | ::Float), read_timeout: #{duration}, write_timeout: #{duration}, ssl_timeout: #{duration} }",remain+["Duration#to_f","Array#min selects input"]]
}
graph=DeadlinePhase.check(File.read(root+"/"+src),ENV["REVOKE"])
phase=ENV["POST_WRITE"] && graph[:after_only]
coerce=ENV["COERCE"] && ENV["DURATION_API"] && (base_ids & [ENV["REVOKE"]]).empty?
if coerce
  raise unless text.sub!("  DEADLINE: untyped","  DEADLINE: "+duration)
  # Post-write slice for checking reads only. Not a class invariant.
  plans["@deadline"]=[duration,base_ids+["fetch dominates private reads"]] if phase
end
changes={}

plans.each do |key,(type,ids)|
  revoked=ids.include?(ENV["REVOKE"]) || (key=="timeouts" && ENV["FIX_ONLY"])
  # Never restore the contradicted BigDecimal signatures on revocation.
  target=(key=="@deadline" && ENV["HOLD_IVAR"]) || revoked ? "untyped" : type
  old=key=="timeouts" ? "untyped" : "::BigDecimal"
  prefix=key=="@deadline" ? "@deadline: " : "private def #{key}: () ?{ (?) -> untyped } -> "
  old="untyped" if text.include?(prefix+"untyped\n")
  raise unless text.sub!(prefix+old+"\n",prefix+target+"\n")
  changes[key]=target
end
RBS::Parser.parse_signature(text)
FileUtils.cp_r(base,out)
File.write("#{out}/#{name}.rbs",text)
File.write(out+".json",JSON.pretty_generate({boot:Digest::SHA256.hexdigest(facts),plans:,changes:,graph:,coerce:!!coerce,post_write_only:!!(coerce && phase),duration_api:!!ENV["DURATION_API"],
 verified:false,rename:false,assumes:["standard ActiveSupport arithmetic, clock and closed writes","before assignment nil raises on subtraction","positive? failure raises"]}))
p changes
if ENV["DURATION_API"] && changes.values.any? { _1.include?(duration) }
  File.write(out+"/duration_api.rbs",<<~RBS)
    class ::ActiveSupport::Duration
      def -: (::Float) -> ::ActiveSupport::Duration
      def positive?: () -> bool
      def to_f: () -> ::Float
    end
  RBS
end
if coerce
  File.write(out+"/duration_float.rbs",<<~RBS)
    class ::Float
      def +: (::ActiveSupport::Duration) -> ::ActiveSupport::Duration
           | ...
    end
  RBS
end
