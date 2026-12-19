require "active_record"
require "action_controller"
require "parslet"
class ProbeRecord < ActiveRecord::Base; end
raise unless ProbeRecord.scope(:hot,-> { all })==:hot
raise unless ProbeRecord.scope(:hot,-> { all }).nil?
raise unless ProbeRecord.scope(:"x-y",-> { all })==:"x-y"
class ProbeController < ActionController::Base; end
raise unless ProbeController.before_action(:login,only: :index)==[:login]
raise unless ProbeController.skip_before_action(:login)==[:login]
raise unless ProbeController.after_action {}.first.is_a?(Proc)
other=Object.new
raise unless ProbeController.before_action(other)==[other]
class ProbeParser < Parslet::Parser; end
raise unless ProbeParser.rule(:hot){str("hot")}==:hot
raise unless ProbeParser.root(:hot)==:root
raise unless ProbeParser.new.hot.is_a?(Parslet::Atoms::Entity)
puts "registration exits and non-symbol callback checked"
