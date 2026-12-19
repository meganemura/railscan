require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
base=File.read("tmp/pre189.rbs")
file="app/helpers/users_helper.rb"
src=File.read("#{root}/#{file}")
raise unless Digest::SHA256.hexdigest(src)=="beaffe905287d8a5975baf1dee5fe092f1465a43c8b59cf6eebab23691833d32"
entries=[]
Dir["verification/targets/lobsters/app/views/**/*.erb"].sort.each do |path|
  raw=File.read(path)
  raw.lines.each_with_index do |line,i|
    next unless line.include?("styled_user_link")
    args=line[/styled_user_link(.*?)%>/,1].strip
    opt=args.split(", ")[2..]&.join(", ").to_s
    raise args unless ["","class: ['u-author', 'h-card']","name: user.username"].include?(opt)
    entries<<[path,i+1,args,Digest::SHA256.hexdigest(raw)]
  end
end
raise entries.size.to_s unless entries.size==24
deps=%w[closed_erb regular_hash string_username fresh_options]
active=!held.intersect?(deps)
body=base.dup
body.sub!("?untyped content","?(::Story | ::Comment | ::ModMailMessage | nil) content") unless held.intersect?(%w[closed_erb view_locals])
body.sub!("?untyped html_options","?::Hash[::Symbol, (::String | ::Array[::String] | ::Hash[::Symbol, ::String] | nil)] html_options") if active
File.write("#{root}/sig/sigfactory/users_helper.rbs",body)
File.write("#{root}/view189-proof.json",JSON.pretty_generate({entries:,deps:,active:,held:}))
rows=[]
needs=deps+%w[core_push class_initialization no_alias_write]
unless held.intersect?(needs)
  key="html_options[:class]"
  src.lines.each_with_index do |line,i|
    next unless (40..60).cover?(i+1)
    next unless line.include?(key)
    rows<<[src.lines.take(i).join.bytesize+line.b.index(key),key,"initialized_strings"].join("\t")
  end
  raise unless rows.size==6
end
File.write("#{root}/classes190.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre189.tsv",File.read("tmp/pre189.tsv"))
File.write("#{root}/view190-proof.json",JSON.pretty_generate({entries:,needs:,rows:,held:,source:Digest::SHA256.hexdigest(src),content:%w[closed_erb view_locals]}))
ARGV.replace([root,"pre189","classes190"])
load File.join(__dir__,"merge_sites.rb")
