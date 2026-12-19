require_relative "params42"
root = ARGV.fetch(0)
dir = "#{root}/sig/sigfactory"
system(RbConfig.ruby, "#{__dir__}/params42.rb", root, exception: true)
evidence = JSON.parse(File.read("#{root}/params42-proof.json"))
held = ENV.fetch("HOLD","").split(",")
allowed = "(::ActionController::Parameters & ::_AllowedParameters)"
changes = []
{"category"=>["Category",%w[self.create! update]],"tag"=>["Tag",%w[self.create update]],
 "mod_mail"=>["ModMail",%w[self.new]]}.each do |file,(owner,selectors)|
  row = evidence.find { |e| e["name"] == "#{file}_params" } or raise
  target = row["file"].sub("/app/controllers/", "/sig/sigfactory/").sub(/\.rb$/, ".rbs")
  ctrl = File.read(target)
  baseline = "tmp/pre-params42/#{file}.rbs"
  text = File.read(baseline)
  needs = %W[#{owner} permission_preserved no_escape standard_model_dispatch ordinary_callbacks]
  active = row["active"] && !held.intersect?(needs)
  if active
    ctrl.sub!(/^(  private def #{file}_params: .* -> )::ActionController::Parameters$/) { $1 + allowed } or raise
    selectors.each do |key|
      result = case key
               when "update" then "bool?"
               when "self.create!" then "::#{owner}"
               else "(::#{owner} & ::#{owner}::_Unsaved)"
               end
      text.sub!(/^  def #{Regexp.escape(key)}: .*$/) { |line| line + "\n    | (#{allowed} attributes) -> #{result}" } or raise
    end
  elsif row["active"]
    ctrl = File.read(target.sub(dir,"tmp/pre-params42"))
  end
  File.write(target,ctrl)
  File.write("#{dir}/#{file}.rbs",text)
  changes << {row:, selectors:, needs:, active:, pin: Digest::SHA256.file(baseline).hexdigest}
end
File.write("#{root}/allowed42-proof.json",JSON.pretty_generate(changes))
source = "tmp/pre-params42/parameters.rbs"
params = File.read(source)
unless held.intersect?(%w[permission_preserved standard_merge])
  params.sub!("interface ::_AllowedParameters\n") { |header| header + "  def merge: (untyped) -> #{allowed}\n" } or raise
end
File.write("#{dir}/action_controller/parameters.rbs", params)
