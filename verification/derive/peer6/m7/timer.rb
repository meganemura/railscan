require_relative "mint_replay"
root,prior,source,out=ARGV
slots=pin(prior,"84ff7f5061f4176b4226494c047863515bf3c16ee83674ac0281c6024576964a").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
sha="b0eef0b0eecdf138f72eaa45567bf223a3d6972ce047c66306c810aba5d0b30b"
pin(source,sha)
duration="::ActiveSupport::Duration"
counts="::Hash[::Integer?, ::Integer]"
rules={
  590=>[duration,[584,:seconds,:coerce,:subtract,:tap,:deadline]],
  591=>["{ open_timeout: #{duration} | ::Float, read_timeout: #{duration}, write_timeout: #{duration}, ssl_timeout: #{duration} }",[590,:min]],
  553=>[counts,[:nullable_group,:distinct_count]],19=>[counts,[553,:forward]],
  558=>["::Integer",[:delete_all]],915=>["::Integer",[:update_all]],
  922=>["::String",[:assignment]],943=>["::String?",[:assignment,:env]],
  448=>["::Redcarpet::Markdown",[:new]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,duration:sha,rules:rules,
  premises:["normal prefix without nonlocal exit; locked duration scalar dispatch; deadline written by fetch before reads and no other writers",
    "active refresh tokens grouped by nullable client_id with single count column and no prior grouping",
    "ordinary relation forwarding, synchronous delete_all and update_all, stock headers assignment and config ENV, standard markdown constructor"]}))
[nil,:coerce,:nullable_group,:assignment].each do |cut|
  rows=slots.map(&:dup)
  raise unless rows[589].sub!(/::BigDecimal$/,"untyped")
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.grep(Integer).any?{|j|rows[j-1].include?("untyped")}
    raise unless rows[i-1].sub!(/\tuntyped\n$/,"\t#{ty}\n")
  end
  File.write("#{out}/#{cut||'all'}.tsv",rows.join)
  groups=rows.drop(1).group_by{|r|r.split("\t").take(3)}
  p [cut,943-rows.grep(/untyped/).size,groups.values.map{|rs|rs.grep(/untyped/).size.then{|n|n==0 ? :full : n==rs.size ? :missing : :partial}}.tally]
end
__END__
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88  app/models/oauth/refresh_token.rb
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890  app/models/oauth/client.rb
e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74  app/models/oauth/client_metadata_document.rb
32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3  app/models/user.rb
acf9116045df3616b3f1ecd6f67865f52cefbcdcf662868f27bcc0886429b641  app/controllers/accounts/outside_apps_controller.rb
5597bf358f0224a53ae82919b01570979e14d0f9706c372e367b28335c9ada26  app/controllers/users/api_tokens_controller.rb
da89af9ad4d3d2a5d860c668cc290090aec7db08dd51df32180acc0358852035  app/controllers/concerns/version_headers.rb
d605c7c4d34b8130b73c22f9fd83b8c23e6c222cfa62907bc465e69a4460a1b0  config/initializers/version.rb
d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe  lib/markdown_renderer.rb
b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c  Gemfile.lock
2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408  db/schema.rb
