require "digest"
require "json"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
rows=[]
%w[string array hash active_record/core active_record/relation].each do |owner|
  sig=File.read("tmp/pre-blank/#{owner}.rbs")
  pin=Digest::SHA256.hexdigest(sig)
  %w[blank? present?].each do |op|
    next if owner=="active_record/relation" && op=="present?"
    needs=["ordinary_lookup",owner,"#{owner}##{op}"]
    needs<<"standard_empty" unless owner=="active_record/core"
    active=(held & needs).empty?
    type=owner=="active_record/core" ? (op=="present?" ? "true" : "false") : "bool"
    if active
      raise unless sig.sub!(/^(  def #{Regexp.escape(op)}: .* -> )untyped$/){$1+type}
    end
    rows<<{owner:,pin:,op:,type:,needs:,active:}
  end
  File.write("#{out}/sig/sigfactory/#{owner}.rbs",sig)
end
File.write("#{out}/blank-flow.json",JSON.pretty_generate({rows:,held:,verified:false}))
