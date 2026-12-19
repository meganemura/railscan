# frozen_string_literal: true
require_relative "group_bridge"

module GroupBridgeCheck
  module_function
  def run(root,prior,report,values)
    flow = DeliveryState.new(root,controllers:true,prior:prior)
    libs = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded
    Dir.mktmpdir do |copy|
      %w[app test extras lib Steepfile].each { FileUtils.cp_r("#{root}/#{_1}",copy) if File.exist?("#{root}/#{_1}") }
      Dir.mkdir("#{copy}/sig")
      Dir.children("#{root}/sig").each { |f| FileUtils.cp_r("#{root}/sig/#{f}","#{copy}/sig") unless f == "sigfactory" }
      dest = "#{copy}/sig/sigfactory"
      flow.render(dest,values)
      delta = DeliveryPositions.compare(root,prior,dest)
      project = Sigfactory::Project.open(copy)
      raise "wrong checker" unless project.class.name == report.fetch("checker")
      project.reading(libs)
      notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
      paths = project.checked_files
      raise unless (flow.rows.map { _1[:path] }.uniq - paths).empty?
      positions = project.call_files(paths).flat_map do |file|
        raise unless file["status"] == "typed"
        file["calls"].map { [[file["path"],*_1.values_at("start","end","method_name")],*_1.values_at("kind","method_decls","return_type")] }
      end
      warn [(notes-report["notes"]).take(2),(report["notes"]-notes).take(2)].inspect unless notes == report["notes"]
      raise "diagnostics" unless notes == report["notes"]
      raise "calls" unless positions.tally == report["positions"].tally
      puts File.readlines("#{dest}/totals_controller.rbs").grep(/def (visible|count_for):/)
      p delta.transform_values { _1[:counts] }
    end
  end
end
