# frozen_string_literal: true
# A controller action takes the result of the final direct framework
# method. The local inside the response is not the response itself.
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
require "test_helper"
require_relative "gateway_scarp"
require_relative "gateway_dispatch"
require_relative "branch_gateway" if ENV["BRANCH_EDGE"] == "1"
if ARGV.first == "scarp"
  raise unless Sigfactory::ScarpProject.available?
  Sigfactory::ScarpProject.prepend(GatewayScarp)
else
  Sigfactory::Project.prepend(ExitGateway)
end
if ENV["BRANCH_EDGE"] == "1"
  (ARGV.first == "scarp" ? Sigfactory::ScarpProject : Sigfactory::Project).prepend(BranchGateway)
end
if %w[1 observe].include?(ENV["RETURN_EDGE"])
  require_relative "return_gateway"
  ARGV.first == "scarp" ? Sigfactory::ScarpProject.prepend(ReturnGateway::ScarpArm) : Sigfactory::Project.prepend(ReturnGateway::SteepArm)
end
$stdout.sync=true
Dir.mktmpdir do |dir|
  Shop.copy(dir,database:true)
  File.write(File.join(dir,Sigfactory::Init::CONFIG),"\nSigfactory.types_from_bodies = true\n",mode:"a")
  config = File.join(dir,"config/application.rb")
  File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
  FileUtils.mkdir_p(File.join(dir,"app/controllers"))
  File.write(File.join(dir,"app/controllers/notice_controller.rb"),<<~'APP')
    class NoticeController < ActionController::Base
      def publish
        total = Integer("1", exception: params[:strict])
        redirect_to "/inbox/#{total}"
      end

      def preview
        total = Integer("1", exception: params[:strict])
        render "preview/#{total}"
      end

      def total
        number = Integer("1", exception: params[:strict])
        number
      end
    end
  APP
  if ENV["BRANCH_CASES"]
    path = File.join(dir,"app/controllers/notice_controller.rb")
    File.write(path,File.read(path).delete_suffix("end\n") + <<~'APP')
      def choose
        total = Integer("1", exception: params[:strict])
        if params[:next]
          redirect_to "/inbox/#{total}"
        else
          redirect_to "/home"
        end
      end

      def conditional
        total = Integer("1", exception: params[:strict])
        redirect_to "/inbox/#{total}" if params[:next]
      end

      def mixed
        total = Integer("1", exception: params[:strict])
        if params[:next]
          render plain: total.to_s, status: 400
        else
          redirect_to "/inbox/#{total}"
        end
      end

      def unsafe_choice
        total = Integer("1", exception: params[:strict])
        params[:next] ? redirect_to("/inbox/#{total}") : total
      end
      end
    APP
  end
  if ENV["EARLY_CASES"]
    raise unless ENV["BRANCH_CASES"]
    path = File.join(dir,"app/controllers/notice_controller.rb")
    File.write(path,File.read(path).delete_suffix("end\n") + <<~'APP')
      def rejected(value)
        total = Integer("1", exception: params[:strict])
        return value if params[:external]
        if params[:next]
          redirect_to "/inbox/#{total}"
        else
          render plain: total.to_s
        end
      end

      def guarded
        total = Integer("1", exception: params[:strict])
        return false if params[:external]
        render plain: total.to_s
      end

      def aborting
        total = Integer("1", exception: params[:strict])
        if params[:next]
          redirect_to "/inbox/#{total}"
        else
          raise ArgumentError
        end
      end
      end
    APP
  end
  if ENV["POSITION_CASES"]
    raise unless ENV["EARLY_CASES"]
    path = File.join(dir,"app/controllers/notice_controller.rb")
    File.write(path,File.read(path).delete_suffix("end\n") + <<~'APP')
      def routed
        total = Integer("1", exception: params[:strict])
        if params[:next]
          redirect_to "/inbox/#{total}", notice: "ok"
        else
          render "failed", status: 400
        end
      end

      def forwarded
        routed
      end

      def uncertain(options)
        total = Integer("1", exception: params[:strict])
        redirect_to "/inbox/#{total}", **options
      end
      end
    APP
  end
  if ENV["CONTRACT_CASES"]
    raise unless ENV["POSITION_CASES"]
    path = File.join(dir,"app/controllers/notice_controller.rb")
    File.write(path,File.read(path).delete_suffix("end\n") + <<~'APP')
      def streaming
        total = Integer("1", exception: params[:strict])
        render "inbox/#{total}", stream: true
      end

      def nonstring
        total = Integer("1", exception: params[:strict])
        render body: [total]
      end
      end
    APP
  end
  if ENV["RETURN_CASES"]
    raise unless ENV["CONTRACT_CASES"]
    path = File.join(dir,"app/controllers/notice_controller.rb")
    File.write(path,File.read(path).delete_suffix("end\n") + <<~'APP')
      def refused
        if params[:blocked]
          return render plain: Integer("1", exception: params[:strict]).to_s
        end
        redirect_to "/ok"
      end

      def again
        refused
      end

      def unresolved
        return Integer("1", exception: params[:strict]) if params[:blocked]
        redirect_to "/ok"
      end
      end
    APP
  end
  if ENV["OVERRIDE"]
    ancestor = ENV["OVERRIDE"] == "related" ? "NoticeController" : "ActionController::Base"
    File.write(File.join(dir,"app/controllers/other_controller.rb"),<<~APP)
      class OtherController < #{ancestor}
        def redirect_to(*args)
          false
        end
      end
    APP
  end
  GatewayDispatch.install(dir,extra:ENV["EARLY_CASES"] ? ["raise"] : []) if ENV["BOOT_LOOKUP"] == "1"
  facts = File.join(dir,".sigfactory/facts.json")
  log = File.join(dir,"evidence.jsonl")
  boots = []
  arms = [false,true,false].map do |enabled|
    lookup = GatewayDispatch.read(dir) if enabled && ENV["BOOT_LOOKUP"] == "1"
    Thread.current[:gateway_parameters] = GatewayDispatch.read(dir,index:2) if lookup && ENV["REST_HASH"] == "1"
    table = enabled && GatewayBoot.table(Sigfactory::Facts.load(facts),Shop.declarations,direct_lookup:lookup)
    Thread.current[:gateway_table] = table
    Thread.current[:gateway_owners] = enabled && GatewayBoot.getters(table)
    Thread.current[:gateway_log] = log
    Thread.current[:gateway_boot] = enabled && Digest::SHA256.file(facts).hexdigest
    FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS))
    status,out,err = Shop.sigfactory(dir,"rbs")
    raise [status,out,err].inspect unless status.zero?
    boots << Digest::SHA256.file(facts).hexdigest
    text = File.readlines(File.join(dir,"sig/sigfactory/notice_controller.rbs")).grep(/def (publish|preview|total|choose|conditional|mixed|unsafe_choice|guarded|aborting|rejected|routed|forwarded|uncertain|streaming|nonstring|refused|again|unresolved):/)
    puts JSON.generate(enabled:,boot:boots.last,text:)
    text
  end
  raise unless boots.uniq.one? && arms.first == arms.last && arms.all? { _1.size == (ENV["RETURN_CASES"] ? 18 : ENV["CONTRACT_CASES"] ? 15 : ENV["POSITION_CASES"] ? 13 : ENV["EARLY_CASES"] ? 10 : ENV["BRANCH_CASES"] ? 7 : 3) }
  puts File.readlines(log).uniq if File.exist?(log)
end
