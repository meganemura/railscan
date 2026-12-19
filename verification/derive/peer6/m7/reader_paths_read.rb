require_relative "lb_setter_read"
dir=ARGV.first
base=members("#{dir}/closed.rbs")
extra={
  %w[::Category edit_user_id]=>["::Integer",%w[merge mass session pk]],
  %w[::Tag edit_user_id]=>["::Integer",%w[merge mass session pk]],
  %w[::Search q]=>["::String",%w[constructors permit text]],
  %w[::Story editing_from_suggestions]=>["true",[]],
  %w[::Story editor]=>["::User",%w[session]],
  %w[::Story fetching_ip]=>["::String",%w[ip]],
  %w[::Story moderation_reason]=>["::String",%w[mass permit text]],
  %w[::Story tags_was]=>["::Array[::Tag]",%w[association arrayStable]]
}
(["none"]+extra.values.flat_map(&:last).uniq).each do |cut|
  expected=base.dup
  extra.each{|key,(t,deps)|expected[key]="() -> (#{t} | nil)" unless deps.include?(cut)}
  actual=members("#{dir}/path-#{cut}.rbs")
  raise cut unless actual==expected
  p [cut,actual.size]
end
