cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.0"
  sha256 arm:   "ba288ac3f2ca392dc9231685083e4ad6c31badc359a54616facbae5b98031178",
         intel: "6d5e17d98ad80b1593e6ef6cc1cf22c9ac1e5deb6cae1ed8e86575572b452ade"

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
