require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
pin=Digest::SHA256.file("#{root}/app/models/flagged_commenters.rb").hexdigest
raise unless pin=="4788221a0acfb7f2edd724a4469ff9c8ef2d08051ed24e33baa391668cb8f5f0"
sig="#{root}/sig/sigfactory"
files={"flagged_commenters"=>"","mod/flagged_controller"=>"mod","application_helper"=>"helper"}.transform_values{|suffix|File.read("tmp/pre208#{suffix}.rbs")}
proof=[]
write=lambda do |name,rbs,deps,file="flagged_commenters"|
  active=!held.intersect?(deps)
  proof<<{name:,rbs:,deps:,active:}
  next unless active
  raise name unless files[file].sub!(/^(  def #{name}: ).*$/){$1+rbs}
end
cache=%w[cache_roundtrip isolated_keys no_mutation clean_epoch]
stats=cache+%w[symbolized_row decimal_float_integer numeric_adapter aggregate_projection]
rows=cache+%w[active_user_rows numeric_adapter grouped_projection no_default_proc]
entry=%w[closed_interval period_string_or_nil]
show=%w[closed_check view_user user_self]
empty="() ?{ (?) -> untyped } -> "
write.call("initialize","(::String?, ?::ActiveSupport::Duration) -> void",entry)
write.call("interval",empty+"::String?",entry)
write.call("aggregates",empty+"{ stddev: (::Float | ::BigDecimal | ::Integer | nil), sum: ::Numeric?, avg: (::Float | ::BigDecimal | ::Integer | nil), n_comments: ::Numeric?, n_commenters: ::Integer }",stats)
%w[stddev_sum_flags avg_sum_flags].each{|n|write.call(n,empty+"::Float",stats+%w[standard_to_f])}
row="{ username: ::String?, rank: ::Integer, sigma: ::Numeric?, n_comments: ::Integer, n_stories: ::Integer, n_flags: ::Numeric, average_flags: ::Numeric, stddev: 0, percent_flagged: ::Numeric }"
map="(::Hash[::Integer, #{row}] & ::_FlagLookup)"
write.call("commenters",empty+map,rows)
write.call("check_list_for","(::User) -> #{row}?",rows+show)
write.call("commenters",empty+map,rows,"mod/flagged_controller")
write.call("possible_flag_warning","(::User, ::User?) -> ::String?",show+%w[render_string users_helper_included view_dispatch no_shadow],"application_helper")
unless held.intersect?(rows)
  files["flagged_commenters"]+="\ninterface _FlagLookup\n  def `[]`: (::Integer) -> #{row}?\nend\n"
end
files.each{|name,body|File.write("#{sig}/#{name}.rbs",body)}
File.write("#{root}/cache208-proof.json",JSON.pretty_generate({pin:,held:,proof:}))
