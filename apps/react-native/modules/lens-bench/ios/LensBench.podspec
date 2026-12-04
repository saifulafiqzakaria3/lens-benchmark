Pod::Spec.new do |s|
  s.name           = 'LensBench'
  s.version        = '1.0.0'
  s.summary        = 'Lens benchmark shim: signposts, launch arguments, memory, thermal state'
  s.description    = 'The only native code in the Lens React Native app.'
  s.author         = ''
  s.homepage       = 'https://docs.expo.dev/modules/'
  s.platforms      = { :ios => '18.0' }
  s.source         = { git: '' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.source_files = "**/*.{h,m,mm,swift,hpp,cpp}"
end
