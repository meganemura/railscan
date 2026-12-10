# frozen_string_literal: true
# rbs_inline: enabled

# railscan reads a booted Rails app's models, writes RBS that names every
# column and association, and reports Steep's diagnostics in the model's
# words. Requiring it loads Steep but never Rails: only the child process
# that `railscan facts` starts boots the app.
require_relative "railscan/version"
require_relative "railscan/cli"
