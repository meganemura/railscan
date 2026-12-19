# frozen_string_literal: true
require "sigfactory"
require "fileutils"
root,source,out = ARGV
noted = Sigfactory::CLI.new(root: root).send(:prepare, frozen: true).first
Dir.mkdir(out)
%w[.sigfactory Steepfile app test].each { FileUtils.cp_r("#{root}/#{_1}",out) }
FileUtils.cp_r(source,"#{out}/sig")
noted.checked_files.each do |path|
  next unless %w[app/models/coupon.rb app/models/dimensions.rb app/models/order/printable.rb].include?(path)
  raise unless path.start_with?("app/","test/") && !path.split("/").include?("..")
  File.write("#{out}/#{path}",noted.source(path))
end
# Fixture experiment. Require the registered ClassMethods hosts and the scope interface.
hosts = Dir["#{source}/**/*.rbs"].select { File.read(_1).include?("extend ::Labelled::ClassMethods") }
raise unless hosts.map { File.basename(_1) }.sort == %w[coupon.rbs customer.rbs]
raise unless Dir["#{source}/**/*.rbs"].any? { File.read(_1).include?("interface ::Order::_Scope_placed\n  def newest_first:") }
File.write("#{out}/sig/body.rbs",<<~RBS)
  interface ::_ModelNames
    def model_name: () -> ::_HumanName
  end
  interface ::_HumanName
    def human: () -> ::String
  end
  module ::Order::PlacedBody : ::Order::ActiveRecord_Relation
    include ::Order::_Scope_placed
  end
RBS
def annotate(path,line,note)
  lines = File.readlines(path)
  raise unless lines.count { _1.strip == line } == 1
  File.write(path,lines.map { _1.strip == line ? "#{_1.chomp} # #{note}\n" : _1 }.join)
end
annotate("#{out}/app/models/concerns/labelled.rb","class_methods do","@implements ::Labelled::ClassMethods")
file = "#{out}/sig/labelled/class_methods.rbs"
File.write(file,File.read(file).sub(/^module ::Labelled::ClassMethods$/, "module ::Labelled::ClassMethods : ::_ModelNames"))
annotate("#{out}/app/models/order.rb","scope :placed, -> { where.not(placed_at: nil) } do","@implements ::Order::PlacedBody")
