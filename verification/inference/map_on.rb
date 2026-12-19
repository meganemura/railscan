# frozen_string_literal: true
# Enable the conditional projection for an isolated synthetic probe.
require "test_helper"
require_relative "map_projection"
Sigfactory::ScarpProject.prepend(MapProjection::ScarpArm)
Sigfactory::Project.prepend(MapProjection::SteepArm)
Thread.current[:project_blocks] = true
