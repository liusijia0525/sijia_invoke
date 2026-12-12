#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint sijia_invoke.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'sijia_invoke'
  s.version          = '0.0.1'
  s.summary          = 'A new Flutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'https://github.com/liusijia0525/sijia_invoke'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'liusijia' => 'liu_sijia@126.com' }

  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.dependency 'sijia_base_kit'
  
  s.platform = :osx, '10.11'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
