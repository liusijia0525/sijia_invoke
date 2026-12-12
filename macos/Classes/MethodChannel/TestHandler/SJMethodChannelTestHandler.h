//
//  SJMethodChannelTestHandler.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import "SJMethodChannel.h"

NS_ASSUME_NONNULL_BEGIN

@interface SJMethodChannelTestHandler : SJMethodChannel

- (void)sum:(NSDictionary *)arguments
      result:(FlutterResult)result;

@end

NS_ASSUME_NONNULL_END
