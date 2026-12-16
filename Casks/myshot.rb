cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.2"
  sha256 arm:   "8ba5e6f4688cf2b452ec5923831a4ebff6e3486ce7e15378fbb76fab31290548",
         intel: "057cdee8e204e808e670d68330b019adf5eeab0247e98aa1ee2252d8e178be46"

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
