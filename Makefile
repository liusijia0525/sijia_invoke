clean:
	flutter clean
	rm -rf build
	rm -rf android/build
	rm -rf android/.gradle
	rm -rf example/android/build
	rm -rf example/android/.gradle
	rm -rf example/android/app/build

get:
	make clean && flutter pub get

upgrade:
	make get && flutter pub upgrade

major:
	make get && flutter pub upgrade --major-versions

outdated:
	make upgrade && flutter pub outdated

doctor:
	flutter doctor --verbose

copy:
	# 删除 plugin 文件夹
	rm -rf ./ohos/src/main/ets/components/plugin
	# 复制 plugin 文件夹
	cp -r ./example/ohos/flutter_plugin/src/main/ets/components/plugin ./ohos/src/main/ets/components/plugin
	# 删除 cpp 文件夹
	rm -rf ./ohos/src/main/cpp
	# 复制 cpp 文件夹
	cp -r ./example/ohos/flutter_plugin/src/main/cpp ./ohos/src/main/cpp