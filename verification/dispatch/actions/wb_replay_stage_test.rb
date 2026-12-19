require_relative "wb_replay_stage"
flags=ReplayStage::FLAGS
images=ReplayStage::IMAGES
raise unless images.uniq.size==flags.size+2
accepted=0
[false,true].each do |dates|
  (0..flags.size).each do |size|
    flags.combination(size).each do |subset|
      env=subset.to_h{|k| [k,"1"]}
      images.each_with_index do |sha,i|
        expected=dates ? (i==size+1 && subset==flags.first(size)) : (i==0 && size.zero?)
        ok=begin
          ReplayStage.validate!(dates,env,sha)
          true
        rescue RuntimeError
          false
        end
        raise [dates,subset,i].inspect unless ok==expected
        accepted+=1 if ok
      end
    end
  end
end
puts "#{accepted}/#{2**(flags.size+1)*images.size} configurations admitted"
