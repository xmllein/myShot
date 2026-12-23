cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.1.0"
  sha256 arm:   "5c941c90a3acc31087f268b5360dfad4a9bde2eb3ffa64a13446175c204755ee",
         intel: "ae63b7f4c1442e1900993c3665f973120181f91a59aa9e55223bef05a88402b1"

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
