cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.3"
  sha256 arm:   "1d9fe5f2e0921829d652bafb06ca28a5073e68d0080f5ce5924fec4b9ed8ab3e",
         intel: "29c5360bc95cc8da3bd141a6ed5b32ad2d463be0264dcd23d076c120b04174a8"

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end
