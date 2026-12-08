# Додає в Runner.xcodeproj ціль віджета SvitloWidget (WidgetKit).
# Запускається в GitHub Actions перед збіркою IPA з віджетом;
# у репозиторії проєкт лишається без неї, щоб звичайна збірка не залежала від App Group.
require 'xcodeproj'

proj = Xcodeproj::Project.open('ios/Runner.xcodeproj')
exit 0 if proj.targets.any? { |t| t.name == 'SvitloWidget' }
app = proj.targets.find { |t| t.name == 'Runner' }
version = File.read('pubspec.yaml')[/^version:\s*([\d.]+)\+(\d+)/]
marketing, build = $1, $2

widget = proj.new_target(:app_extension, 'SvitloWidget', :ios, '15.5')
group = proj.main_group.new_group('SvitloWidget', 'SvitloWidget')
widget.add_file_references([group.new_file('SvitloWidget.swift')])
group.new_file('Info.plist')
font = group.new_file('Unbounded.ttf')
widget.add_resources([font])
group.new_file('SvitloWidget.entitlements')
widget.add_system_frameworks(%w[WidgetKit SwiftUI])

widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'ua.svitlo.svitloUa.SvitloWidget'
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'SvitloWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = 'SvitloWidget/SvitloWidget.entitlements'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['MARKETING_VERSION'] = marketing
  s['CURRENT_PROJECT_VERSION'] = build
  s['SKIP_INSTALL'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
end

app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
end

# Підпис для TestFlight: команда розробника з GitHub Secrets, автоматичний підпис
# (Xcode сам створює сертифікат і профілі через ключ App Store Connect API).
team = ENV['TEAM_ID'].to_s
unless team.empty?
  [app, widget].each do |t|
    t.build_configurations.each do |c|
      c.build_settings['DEVELOPMENT_TEAM'] = team
      c.build_settings['CODE_SIGN_STYLE'] = 'Automatic'
      c.build_settings['CODE_SIGN_IDENTITY'] = 'Apple Development'
      c.build_settings.delete('CODE_SIGN_IDENTITY[sdk=iphoneos*]')
      c.build_settings.delete('PROVISIONING_PROFILE_SPECIFIER')
    end
  end
end

app.add_dependency(widget)
embed = app.new_copy_files_build_phase('Embed App Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embed.add_file_reference(widget.product_reference, true).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# Вбудовування має йти до скриптів Flutter («Thin Binary»), інакше Xcode бачить цикл.
app.build_phases.delete(embed)
idx = app.build_phases.index { |p| p.is_a?(Xcodeproj::Project::Object::PBXResourcesBuildPhase) }
app.build_phases.insert(idx + 1, embed)

proj.save
puts "SvitloWidget #{marketing} (#{build}) added"
