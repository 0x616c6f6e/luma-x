#!/usr/bin/env ruby
# frozen_string_literal: true

# Automatically configures ios/Runner.xcodeproj to:
#   1. Register VPNManager.swift and Runner.entitlements on the Runner target
#   2. Create (or update) the PacketTunnel NEPacketTunnelProvider app extension target
#   3. Link NetworkExtension.framework and ios/Frameworks/MihomoCore.xcframework
#   4. Embed PacketTunnel.appex into Runner.app/PlugIns
#
# Usage (macOS / GitHub Actions macos-latest):
#   gem install xcodeproj
#   ruby ios/scripts/configure_packet_tunnel.rb

require 'xcodeproj'

PROJECT_PATH = File.expand_path('../Runner.xcodeproj', __dir__)
BUNDLE_ID = ENV.fetch('LUMAX_BUNDLE_ID', 'com.xz6.8cT9Q')
TUNNEL_BUNDLE_ID = "#{BUNDLE_ID}.PacketTunnel"
DEPLOYMENT_TARGET = '15.0'

abort("Xcode project not found at #{PROJECT_PATH}") unless File.exist?(PROJECT_PATH)

project = Xcodeproj::Project.open(PROJECT_PATH)
runner_target = project.targets.find { |t| t.name == 'Runner' }
abort('Runner target not found in Runner.xcodeproj') unless runner_target

# 1. Configure Runner target (Bundle ID, Entitlements, VPNManager.swift)
runner_group = project.main_group.find_subpath('Runner', true)
vpn_manager_ref = runner_group.files.find { |f| f.path == 'VPNManager.swift' } ||
                  runner_group.new_reference('VPNManager.swift')

unless runner_target.source_build_phase.files_references.include?(vpn_manager_ref)
  runner_target.source_build_phase.add_file_reference(vpn_manager_ref)
end

runner_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = BUNDLE_ID
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT_TARGET
end

# 2. Create or update PacketTunnel App Extension target
tunnel_target = project.targets.find { |t| t.name == 'PacketTunnel' }
unless tunnel_target
  tunnel_target = project.new_target(
    :app_extension,
    'PacketTunnel',
    :ios,
    DEPLOYMENT_TARGET
  )
end

tunnel_group = project.main_group.find_subpath('PacketTunnel', true)
tunnel_group.set_source_tree('<group>')
tunnel_group.set_path('PacketTunnel')

provider_ref = tunnel_group.files.find { |f| f.path == 'PacketTunnelProvider.swift' } ||
               tunnel_group.new_reference('PacketTunnelProvider.swift')

unless tunnel_target.source_build_phase.files_references.include?(provider_ref)
  tunnel_target.source_build_phase.add_file_reference(provider_ref)
end

tunnel_target.product_reference.path = 'PacketTunnel.appex'

tunnel_target.build_configurations.each do |config|
  config.build_settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
  config.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = TUNNEL_BUNDLE_ID
  config.build_settings['INFOPLIST_FILE'] = 'PacketTunnel/Info.plist'
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'PacketTunnel/PacketTunnel.entitlements'
  config.build_settings['SWIFT_VERSION'] = '5.0'
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT_TARGET
  config.build_settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  config.build_settings['CURRENT_PROJECT_VERSION'] = '$(FLUTTER_BUILD_NUMBER)'
  config.build_settings['MARKETING_VERSION'] = '$(FLUTTER_BUILD_NAME)'
  config.build_settings['SKIP_INSTALL'] = 'YES'
  config.build_settings['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  config.build_settings['FRAMEWORK_SEARCH_PATHS'] = ['$(inherited)', '$(PROJECT_DIR)/Frameworks']
  config.build_settings['OTHER_LDFLAGS'] = ['$(inherited)', '-lresolv']
end

# 3. Link NetworkExtension.framework & MihomoCore.xcframework
frameworks_group = project.frameworks_group
ne_ref = frameworks_group.files.find { |f| f.path == 'System/Library/Frameworks/NetworkExtension.framework' } ||
         frameworks_group.new_reference('System/Library/Frameworks/NetworkExtension.framework', :sdk_root)

unless tunnel_target.frameworks_build_phase.files_references.include?(ne_ref)
  tunnel_target.frameworks_build_phase.add_file_reference(ne_ref)
end

xcframework_path = File.expand_path('../Frameworks/MihomoCore.xcframework', __dir__)
if File.exist?(xcframework_path)
  mihomo_ref = frameworks_group.files.find { |f| f.path == 'Frameworks/MihomoCore.xcframework' } ||
               frameworks_group.new_reference('Frameworks/MihomoCore.xcframework')
  unless tunnel_target.frameworks_build_phase.files_references.include?(mihomo_ref)
    tunnel_target.frameworks_build_phase.add_file_reference(mihomo_ref)
  end
  puts 'Linked MihomoCore.xcframework into PacketTunnel target.'
else
  puts "Warning: #{xcframework_path} not found yet; skipping MihomoCore link."
end

# 4. Embed PacketTunnel.appex into Runner.app/PlugIns
unless runner_target.dependencies.any? { |d| d.target == tunnel_target }
  runner_target.add_dependency(tunnel_target)
end

embed_phase = runner_target.copy_files_build_phases.find { |p| p.name == 'Embed App Extensions' }
unless embed_phase
  embed_phase = runner_target.new_copy_files_build_phase('Embed App Extensions')
  embed_phase.dst_subfolder_spec = '13' # PlugIns
  embed_phase.dst_path = ''
end

unless embed_phase.files_references.include?(tunnel_target.product_reference)
  build_file = embed_phase.add_file_reference(tunnel_target.product_reference)
  build_file.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
end

# Xcode 15+ requires "Embed App Extensions" to run BEFORE Flutter's "Thin Binary"
# script phase, otherwise Xcode reports: "Cycle inside Runner".
thin_binary_index = runner_target.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
if thin_binary_index
  runner_target.build_phases.delete(embed_phase)
  runner_target.build_phases.insert(thin_binary_index, embed_phase)
end

project.save
puts "Successfully configured PacketTunnel (#{TUNNEL_BUNDLE_ID}) in #{PROJECT_PATH}."
