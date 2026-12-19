require "rbconfig"
root=ARGV.fetch(0)
%w[owner187 view189 hat191 memo195].each do |script|
  env=script=="hat191" ? {"CLASS_ROWS"=>"#{root}/merged.tsv"} : {}
  system(env,RbConfig.ruby,File.join(__dir__,"#{script}.rb"),root,exception:true,out:File::NULL)
end
