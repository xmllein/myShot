cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.1"
  sha256 arm:   "d4022d6ff8a9dbfec4806adaa8968168c0fbe6d196a85fdf488d7b4916f13cab",
         intel: "4e43e72eb0e05d69bc13140566d3d609869a74be33ac1ada34beca964d4f4028"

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
