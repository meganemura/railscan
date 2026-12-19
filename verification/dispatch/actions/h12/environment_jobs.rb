require "json"
require "digest"
root = ARGV.fetch(0)
dir = "#{root}/sig/sigfactory"
held = ENV.fetch("HOLD", "")
rules = {}
pins = {}
def baseline(file, pins)
  path = "tmp/pre-envjob/#{file}.rbs"
  pins[path] = Digest::SHA256.file(path).hexdigest
  File.read(path)
end
rails = baseline("rails", pins)
rules["Rails.env"] = %w[standard_environment]
unless held == "standard_environment"
  rails.sub!("def self.env: () ?{ (untyped) -> untyped } -> untyped",
             "def self.env: () ?{ (untyped) -> untyped } -> ::ActiveSupport::EnvironmentInquirer") or raise
  rails << "\nclass ::ActiveSupport::StringInquirer < ::String\nend\n"
  rails << "class ::ActiveSupport::EnvironmentInquirer < ::ActiveSupport::StringInquirer\n"
  %w[development test production].each do |name|
    rules["EnvironmentInquirer##{name}?"] = ["standard_environment", name]
    rails << "  def #{name}?: () -> bool\n" unless held == name
  end
  rails << "end\n"
end
job = baseline("class_methods", pins)
rules["queue_as"] = %w[queue_writer standard_part no_break]
unless rules["queue_as"].include?(held)
  job.sub!("def queue_as: (?untyped part_name) ?{ (untyped) -> untyped } -> untyped",
           "def queue_as: (?untyped part_name) -> ::String\n" \
           "              | (?untyped part_name) { (?) -> untyped } -> ::Proc") or raise
end
File.write("#{dir}/rails.rbs", rails)
File.write("#{dir}/active_job/queue_name/class_methods.rbs", job)
File.write("#{root}/environment_jobs.json", JSON.pretty_generate({pins:, held:, conditional: rules}))
