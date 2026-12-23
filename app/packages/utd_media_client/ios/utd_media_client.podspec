Pod::Spec.new do |s|
  s.name                = 'utd_media_client'
  s.version             = '2.7.0'
  s.summary             = 'UTD Media Client — real-time audio and video.'
  s.description         = 'UTD Media Client — real-time audio and video.'
  s.homepage            = 'https://utdsoftware.com/'
  s.license             = { :file => '../LICENSE' }
  s.author              = { 'UTD Software' => 'contact@utdsoftware.com' }
  s.source              = { :path => '.' }
  s.source_files        = 'Classes/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.platform            = :ios, '13.0'
  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version       = '5.0'
  s.static_framework    = true

  s.dependency 'Flutter'
  s.dependency 'WebRTC-SDK', '144.7559.01'
  s.dependency 'flutter_webrtc'
end
