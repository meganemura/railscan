require "json"
require "digest"
prior,trial,out=ARGV
args=%w[redirect_uri code_challenge]
def slots(dir)
  File.readlines(File.join(dir,"count/sigfactory.tsv"),chomp:true).to_h{|l|*key,type=l.split("\t");[key,type]}
end
before,after=[prior,trial].map{|d|slots(d)}
raise unless before.size==943 && before.keys==after.keys
changed=before.keys.select{|k|before[k]!=after[k]}
raise unless changed==args.map{|a|["::Oauth::AuthorizationCode","true","generate!","param:"+a]}
raise unless changed.all?{|k|before[k]=="untyped" && after[k]=="::String"}
paths=JSON.parse(File.read(trial+"/keyword.rbs.json")).fetch("paths")
raise unless paths.size==5
evidence={}
%w[mixed live fixture].each do |mode|
  %w[s r].each do |engine|
    key="#{mode}.#{engine}"
    old,new=[prior,trial].map{|dir|JSON.parse(File.read(File.join(dir,key+".json")))}
    entries=[]
    new.fetch("files").each do |f|
      next unless f["kind"]=="ruby"
      f["calls"].each do |r|
        next unless r["method_name"]=="generate!" && r["method_decls"]==["::Oauth::AuthorizationCode.generate!"]
        entries<<[f["path"],r["start"]["line"]]
      end
    end
    raise unless entries==paths.reject{|p|p["fixture"]}.map{|p|p.values_at("file","line")}
    if engine=="s"
      file=old.fetch("files").find{|f|f["path"]=="app/models/oauth/authorization_code.rb"}
      site=file.fetch("calls").select{|c|c["method_name"]=="create!" && c.dig("start","line")==35}
      raise unless site.one? && site.first["kind"]=="typed"
      kw=site.first.fetch("keywords")
      args.each{|a|raise unless kw.fetch(a)=="untyped";kw[a]="::String"}
    end
    raise key unless old==new
    evidence[key]=entries
  end
end
File.write(out,JSON.pretty_generate({slots:changed,reported:evidence,source_only:paths.select{|p|p["fixture"]},
  dependency:Digest::SHA256.file(trial+"/keyword.rbs.json").hexdigest,verified:false,rename:false}))
