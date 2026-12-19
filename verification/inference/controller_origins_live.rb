# frozen_string_literal: true
require "test_helper"
require_relative "controller_origins"
require_relative "gateway_dispatch"
api = ControllerOrigins.contracts("lib/sigfactory/contracts.json")
Dir.mktmpdir do |dir|
  Shop.copy(dir,database:true)
  FileUtils.remove_entry(File.join(dir,"sig"))
  File.write(File.join(dir,Sigfactory::Init::CONFIG),"\nSigfactory.types_from_bodies = true\n",mode:"a")
  config = File.join(dir,"config/application.rb")
  File.write(config,File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
  FileUtils.mkdir_p(File.join(dir,"app/controllers"))
  path = "app/controllers/notice_controller.rb"
  src = <<~'CODE'
    class NoticeController < ActionController::Base
      def publish
        return redirect_to("/home") if params[:home]
        render plain: "ok"
      end
      def decide
        if params[:choice]
          redirect_to "/home"
        else
          head :ok
        end
      end
      def handle
        return if params[:none]
        render plain: "ready"
      end
      def unknown
        return params[:unknown] if params[:choice]
        redirect_to "/home"
      end
      def escape
        dest = [1].each { break "/ready" }
        redirect_to dest
      end
      def status
        value = [1].each { break :ok }
        head value
      end
      def mixed
        value = [1].each { return :cancel if params[:exit]; break :ok }
        head value
      end
      def uncertain
        render plain: params[:value]
      end
    end
  CODE
  File.write(File.join(dir,path),src)
  GatewayDispatch.install(dir,extra:api.keys.map(&:to_s))
  status,out,err = Shop.sigfactory(dir,"rbs")
  raise [out,err].inspect unless status.zero?
  lookup = GatewayDispatch.read(dir).fetch("NoticeController")
  boot = Digest::SHA256.file(File.join(dir,Sigfactory::Workspace::FACTS)).hexdigest
  sites = {}
  rows = NormalTailGraph.index({path=>src})
  rows.values.each do |row|
    row[:fn].breadth_first_search do |node|
      if Prism::CallNode === node && (rule = api[node.name])
        chain = lookup.fetch(node.name.to_s)
        if chain.map { |owner,name| "#{owner}##{name}" } == rule[:member]["by"].select { _1.end_with?("##{node.name}") }
          sites[NormalTailGraph.site(row,node)] = rule.merge(complete:true,dependencies:[boot,chain,*rule[:assumed]])
        end
      end
      false
    end
  end
  file = File.join(dir,"sig/sigfactory/notice_controller.rbs")
  base = File.read(file)
  changed = base.dup
  proofs = rows.values.filter_map { ControllerOrigins.derive(_1,sites,nonlocal:ENV["NONLOCAL"] == "1") }
  proofs.each do |proof|
    name = proof[:key].last
    type = proof[:types].join(" | ")
    changed.sub!(/(def #{name}: .* -> )untyped$/, "\\1(#{type})")
  end
  [base,changed].each do |text|
    File.write(file,text)
    project = Shop.project(dir)
    errors = project.diagnostics.map { |d,_| [d.line,d.message] }
    puts JSON.generate(boot:,proofs:proofs.map { _1[:key].last },lookup:lookup.slice("render","head","redirect_to"),
      signatures:text.lines.grep(/def /),errors:,failed:project.failed.keys)
  end
end
