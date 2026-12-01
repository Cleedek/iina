//
//  FFmpegController.m
//  iina
//
//  Created by lhc on 9/6/2017.
//  Copyright © 2017 lhc. All rights reserved.
//

#import "FFmpegController.h"
#import <Accelerate/Accelerate.h>
#import <Cocoa/Cocoa.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdocumentation"
#import <libavcodec/avcodec.h>
#import <libavcodec/codec_desc.h>
#import <libavformat/avformat.h>
#import <libswscale/swscale.h>
#import <libavutil/imgutils.h>
#import <libavutil/mastering_display_metadata.h>
#import <libavutil/mem.h>
#pragma clang diagnostic pop

#import "IINA-Swift.h"

#define LOG_DEBUG(msg, ...) [FFmpegLogger debug:([NSString stringWithFormat:(msg), ##__VA_ARGS__])];
#define LOG_ERROR(msg, ...) [FFmpegLogger error:([NSString stringWithFormat:(msg), ##__VA_ARGS__])];
#define LOG_WARN(msg, ...) [FFmpegLogger warn:([NSString stringWithFormat:(msg), ##__VA_ARGS__])];

#define THUMB_COUNT_DEFAULT 100

#define CHECK_NOTNULL(ptr,msg) if (ptr == NULL) {\
LOG_ERROR(@"Error when getting thumbnails: %@", msg);\
return -1;\
}

#define CHECK_SUCCESS(ret,msg) if (ret < 0) {\
LOG_ERROR(@"Error when getting thumbnails: %@ (%d)", msg, ret);\
return -1;\
}

#define CHECK(ret,msg) if (!(ret)) {\
LOG_ERROR(@"Error when getting thumbnails: %@", msg);\
return -1;\
}

@implementation FFThumbnail

@end


@interface FFmpegController () {
  NSMutableArray<FFThumbnail *> *_thumbnails;
  NSMutableArray<FFThumbnail *> *_thumbnailPartialResult;
  NSMutableSet *_addedTimestamps;
  NSOperationQueue *_queue;
  double _timestamp;
}

- (int)getPeeksForFile:(NSString *)file thumbnailsWidth:(int)thumbnailsWidth;
- (void)saveThumbnail:(AVFrame *)pFrame width:(int)width height:(int)height index:(int)index realTime:(int)second forFile:(NSString *)file;

@end


@implementation FFmpegController

- (instancetype)init
{
  self = [super init];
  if (self) {
    self.thumbnailCount = THUMB_COUNT_DEFAULT;
    _thumbnails = [[NSMutableArray alloc] init];
    _thumbnailPartialResult = [[NSMutableArray alloc] init];
    _addedTimestamps = [[NSMutableSet alloc] init];
    _queue = [[NSOperationQueue alloc] init];
    _queue.maxConcurrentOperationCount = 1;
  }
  return self;
}

// MARK: - Generating Thumbnails

- (void)generateThumbnailForFile:(NSString *)file
                      thumbWidth:(int)thumbWidth
{
  [_queue cancelAllOperations];
  NSBlockOperation *op = [[NSBlockOperation alloc] init];
  __weak NSBlockOperation *weakOp = op;
  [op addExecutionBlock:^(){
    if ([weakOp isCancelled]) {
      return;
    }
    self->_timestamp = CACurrentMediaTime();
    int success = [self getPeeksForFile:file thumbnailsWidth:thumbWidth];
    if (self.delegate) {
      [self.delegate didGenerateThumbnails:[NSArray arrayWithArray:self->_thumbnails]
                                   forFile: file
                                 succeeded:(success < 0 ? NO : YES)];
    }
  }];
  [_queue addOperation:op];
}

- (int)getPeeksForFile:(NSString *)file
       thumbnailsWidth:(int)thumbnailsWidth
{
  int i, ret;

  char *cFilename = strdup(file.fileSystemRepresentation);
  [_thumbnails removeAllObjects];
  [_thumbnailPartialResult removeAllObjects];
  [_addedTimestamps removeAllObjects];

  // Register all formats and codecs. mpv should have already called it.
  // av_register_all();

  // Open video file
  AVFormatContext *pFormatCtx = NULL;
  ret = avformat_open_input(&pFormatCtx, cFilename, NULL, NULL);
  free(cFilename);
  CHECK_SUCCESS(ret, @"Cannot open video")

  // Find stream information
  ret = avformat_find_stream_info(pFormatCtx, NULL);
  CHECK_SUCCESS(ret, @"Cannot get stream info")

  // Find the first video stream
  int videoStream = -1;
  for (i = 0; i < pFormatCtx->nb_streams; i++)
    if (pFormatCtx->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_VIDEO) {
      videoStream = i;
      break;
    }
  CHECK_SUCCESS(videoStream, @"No video stream")

  // Get the codec context for the video stream
  AVStream *pVideoStream = pFormatCtx->streams[videoStream];

  AVRational videoAvgFrameRate = pVideoStream->avg_frame_rate;

  // Check whether the denominator (AVRational.den) is zero to prevent division-by-zero
  if (videoAvgFrameRate.den == 0 || av_q2d(videoAvgFrameRate) == 0) {
    LOG_DEBUG(@"Avg frame rate = 0, ignore");
    return -1;
  }

  // Find the decoder for the video stream
  const AVCodec *pCodec = avcodec_find_decoder(pVideoStream->codecpar->codec_id);
  CHECK_NOTNULL(pCodec, @"Unsupported codec")

  // Open codec
  AVCodecContext *pCodecCtx = avcodec_alloc_context3(pCodec);
  AVDictionary *optionsDict = NULL;

  avcodec_parameters_to_context(pCodecCtx, pVideoStream->codecpar);
  pCodecCtx->time_base = pVideoStream->time_base;

  if (pCodecCtx->pix_fmt < 0 || pCodecCtx->pix_fmt >= AV_PIX_FMT_NB) {
    avcodec_free_context(&pCodecCtx);
    avformat_close_input(&pFormatCtx);
    LOG_ERROR(@"Error when getting thumbnails: Pixel format is null");
    return -1;
  }

  ret = avcodec_open2(pCodecCtx, pCodec, &optionsDict);
  CHECK_SUCCESS(ret, @"Cannot open codec")

  // Allocate video frame
  AVFrame *pFrame = av_frame_alloc();
  CHECK_NOTNULL(pFrame, @"Cannot alloc video frame")

  // Allocate the output frame
  // We need to convert the video frame to RGBA to satisfy CGImage's data format
  int thumbWidth = thumbnailsWidth;
  int thumbHeight = (float)thumbWidth / ((float)pCodecCtx->width / pCodecCtx->height);

  AVFrame *pFrameRGB = av_frame_alloc();
  CHECK_NOTNULL(pFrameRGB, @"Cannot alloc RGBA frame")

  pFrameRGB->width = thumbWidth;
  pFrameRGB->height = thumbHeight;
  pFrameRGB->format = AV_PIX_FMT_RGBA;

  // Determine required buffer size and allocate buffer
  int size = av_image_get_buffer_size(pFrameRGB->format, thumbWidth, thumbHeight, 1);
  uint8_t *pFrameRGBBuffer = (uint8_t *)av_malloc(size);

  // Assign appropriate parts of buffer to image planes in pFrameRGB
  ret = av_image_fill_arrays(pFrameRGB->data,
                             pFrameRGB->linesize,
                             pFrameRGBBuffer,
                             pFrameRGB->format,
                             pFrameRGB->width,
                             pFrameRGB->height, 1);
  CHECK_SUCCESS(ret, @"Cannot fill data for RGBA frame")

  // Create a sws context for converting color space and resizing
  CHECK(pCodecCtx->pix_fmt != AV_PIX_FMT_NONE, @"Pixel format is none")
  struct SwsContext *sws_ctx = sws_getContext(pCodecCtx->width, pCodecCtx->height, pCodecCtx->pix_fmt,
                                              pFrameRGB->width, pFrameRGB->height, pFrameRGB->format,
                                              SWS_BILINEAR,
                                              NULL, NULL, NULL);

  // Get duration and interval
  int64_t duration = av_rescale_q(pFormatCtx->duration, AV_TIME_BASE_Q, pVideoStream->time_base);
  double interval = duration / (double)self.thumbnailCount;
  double timebaseDouble = av_q2d(pVideoStream->time_base);
  AVPacket packet;

  // For each preview point
  for (i = 0; i <= self.thumbnailCount; i++) {
    int64_t seek_pos = interval * i + pVideoStream->start_time;

    avcodec_flush_buffers(pCodecCtx);

    // Seek to time point
    // avformat_seek_file(pFormatCtx, videoStream, seek_pos-interval, seek_pos, seek_pos+interval, 0);
    ret = av_seek_frame(pFormatCtx, videoStream, seek_pos, AVSEEK_FLAG_BACKWARD);
    CHECK_SUCCESS(ret, @"Cannot seek")

    avcodec_flush_buffers(pCodecCtx);

    // Read and decode frame
    while(av_read_frame(pFormatCtx, &packet) >= 0) {
      @try {
        // Make sure it's video stream
        if (packet.stream_index == videoStream) {

          // Decode video frame
          if (avcodec_send_packet(pCodecCtx, &packet) < 0)
            break;

          ret = avcodec_receive_frame(pCodecCtx, pFrame);
          if (ret < 0) {  // something happened
            if (ret == AVERROR(EAGAIN))  // input not ready, retry
              continue;
            else
              break;
          }

          // Check if duplicated
          NSNumber *currentTimeStamp = @(pFrame->best_effort_timestamp);
          if ([_addedTimestamps containsObject:currentTimeStamp]) {
            double currentTime = CACurrentMediaTime();
            if (currentTime - _timestamp > 1) {
              if (self.delegate) {
                [self.delegate didUpdateThumbnails:NULL forFile: file withProgress: i];
                _timestamp = currentTime;
              }
            }
            break;
          } else {
            [_addedTimestamps addObject:currentTimeStamp];
          }

          // Convert the frame to RGBA
          ret = sws_scale(sws_ctx,
                          (const uint8_t* const *)pFrame->data,
                          pFrame->linesize,
                          0,
                          pCodecCtx->height,
                          pFrameRGB->data,
                          pFrameRGB->linesize);
          CHECK_SUCCESS(ret, @"Cannot convert frame")

          // Save the frame to disk
          [self saveThumbnail:pFrameRGB
                        width:pFrameRGB->width
                       height:pFrameRGB->height
                        index:i
                     realTime:(pFrame->best_effort_timestamp * timebaseDouble)
                      forFile:file];
          break;
        }
      } @finally {
        // Free the packet
        av_packet_unref(&packet);
      }
    }
  }
  // Free the scaler
  sws_freeContext(sws_ctx);

  // Free the RGB image
  av_free(pFrameRGBBuffer);
  av_frame_free(&pFrameRGB);
  // Free the YUV frame
  av_frame_free(&pFrame);

  // Free the codec
  avcodec_free_context(&pCodecCtx);
  // Close the video file
  avformat_close_input(&pFormatCtx);

  // LOG_DEBUG(@"Thumbnails generated.");
  return 0;
}


- (void)saveThumbnail:(AVFrame *)pFrame width
                     :(int)width height
                     :(int)height index
                     :(int)index realTime
                     :(int)second forFile
                     :(NSString *)file
{
  // Create CGImage
  CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();

  CGContextRef cgContext = CGBitmapContextCreate(pFrame->data[0],  // it's converted to RGBA so could be used directly
                                                 width, height,
                                                 8,  // 8 bit per component
                                                 width * 4,  // 4 bytes(rgba) per pixel
                                                 rgb,
                                                 (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGImageRef cgImage = CGBitmapContextCreateImage(cgContext);

  // Create NSImage
  NSImage *image = [[NSImage alloc] initWithCGImage:cgImage size: NSZeroSize];

  // Free resources
  CFRelease(rgb);
  CFRelease(cgContext);
  CFRelease(cgImage);

  // Add to list
  FFThumbnail *tb = [[FFThumbnail alloc] init];
  tb.image = image;
  tb.realTime = second;
  [_thumbnails addObject:tb];
  [_thumbnailPartialResult addObject:tb];
  // Post update notification
  double currentTime = CACurrentMediaTime();
  if (currentTime - _timestamp >= 0.2) {  // min notification interval: 0.2s
    if (_thumbnailPartialResult.count >= 10 || (currentTime - _timestamp >= 1 && _thumbnailPartialResult.count > 0)) {
      if (self.delegate) {
        [self.delegate didUpdateThumbnails:[NSArray arrayWithArray:_thumbnailPartialResult]
                                   forFile: file
                              withProgress: index];
      }
      [_thumbnailPartialResult removeAllObjects];
      _timestamp = currentTime;
    }
  }
}

// MARK: - Probing Video

+ (NSDictionary *)probeVideoInfoForFile:(nonnull NSString *)file
{
  int ret;
  int64_t duration;

  char *cFilename = strdup(file.fileSystemRepresentation);

  AVFormatContext *pFormatCtx = NULL;
  ret = avformat_open_input(&pFormatCtx, cFilename, NULL, NULL);
  free(cFilename);
  if (ret < 0) {
    LOG_ERROR(@"Error when opening file %@ to obtain info: %s (%d)", file, av_err2str(ret), ret);
    return NULL;
  }

  duration = pFormatCtx->duration;
  if (duration <= 0) {
    ret = avformat_find_stream_info(pFormatCtx, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Error when probing %@ to obtain info: %s (%d)", file, av_err2str(ret), ret);
      duration = -1;
    } else
      duration = pFormatCtx->duration;
  }

  // In addition to the duration IINA is interested metadata tags, especially the title tag. In many
  // formats metadata is attached to the container itself. However in Ogg files metadata is attached
  // to the stream. If the title tag is not found in the metadata from the container then search for
  // an audio stream. If an audio stream with metadata containing a title tag is found then use the
  // metadata from the stream instead of from the container. This addresses issue #5314.
  AVDictionary *metadata = pFormatCtx->metadata;
  if (av_dict_get(metadata, "title", NULL, 0) == NULL) {
    ret = av_find_best_stream(pFormatCtx, AVMEDIA_TYPE_AUDIO, -1, -1, NULL, 0);
    if (ret < 0) {
      // Don't report an error when there isn't an audio stream.
      if (ret != AVERROR_STREAM_NOT_FOUND) {
        LOG_ERROR(@"Error when probing %@ to obtain best stream: %s (%d)", file, av_err2str(ret), ret);
      }
    } else if (av_dict_get(pFormatCtx->streams[ret]->metadata, "title", NULL, 0) != NULL) {
      metadata = pFormatCtx->streams[ret]->metadata;
    }
  }

  NSMutableDictionary *info = [[NSMutableDictionary alloc] init];
  info[@"@iina_duration"] = duration == -1 ? [NSNumber numberWithInt:-1] : [NSNumber numberWithDouble:(double)duration / AV_TIME_BASE];
  AVDictionaryEntry *tag = NULL;
  while ((tag = av_dict_get(metadata, "", tag, AV_DICT_IGNORE_SUFFIX))) {
    // FFmpeg may return strings that are not valid. See issue #5602.
    const NSString *key = [NSString stringWithCString:tag->key encoding:NSUTF8StringEncoding];
    if (!key) {
      LOG_WARN(@"Cannot construct a string for a metadata tag key");
      continue;
    }
    const NSString *value = [NSString stringWithCString:tag->value encoding:NSUTF8StringEncoding];
    if (!value) {
      LOG_WARN(@"Cannot construct a string for the value of the metadata tag key: %@", key);
      continue;
    }
    info[key] = value;
  }

  avformat_close_input(&pFormatCtx);
  avformat_free_context(pFormatCtx);

  return info;
}

// MARK: - Decoding Image

+ (NSImage *)createNSImageWithContentsOfURL:(nonnull NSURL *)url
{
  // Variables holding objects that will need to be freed.
  AVFormatContext *pFormatCtx = NULL;
  AVCodecContext *pCodecCtx = NULL;
  AVPacket *packet = NULL;
  AVFrame *pFrame = NULL;
  AVFrame *pFrameRGB = NULL;
  uint8_t *pFrameRGBBuffer = NULL;
  struct SwsContext *swsContext = NULL;
  CGColorSpaceRef cgColorSpace = NULL;
  CGContextRef cgContext = NULL;
  CGImageRef cgImage = NULL;

  @try {
#if DEBUG
    LOG_DEBUG(@"Creating image with contents of file: %s", url.fileSystemRepresentation)
#endif

    int ret = avformat_open_input(&pFormatCtx, url.fileSystemRepresentation, NULL, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Error when opening file %@ to construct NSImage: %s (%d)", url, av_err2str(ret), ret);
      return NULL;
    }

    ret = avformat_find_stream_info(pFormatCtx, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Cannot get stream info: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }

    // Expecting image files to have one video stream.
    if (pFormatCtx->nb_streams != 1) {
      LOG_ERROR(@"Expected one stream found: %d", pFormatCtx->nb_streams);
      return NULL;
    }
    const AVStream *pVideoStream = pFormatCtx->streams[0];
    const enum AVMediaType codecType = pVideoStream->codecpar->codec_type;
    if (codecType != AVMEDIA_TYPE_VIDEO) {
      LOG_ERROR(@"Unexpected stream type: %s (%d)", av_get_media_type_string(codecType), codecType);
      return NULL;
    }
    // Expecting the number of frames to be unknown (0) or 1.
    if (pVideoStream->nb_frames > 1) {
      LOG_ERROR(@"Expected one frame found: %lld", pVideoStream->nb_frames);
      return NULL;
    }

    const AVCodec *pCodec = avcodec_find_decoder(pVideoStream->codecpar->codec_id);
    if (!pCodec) {
      LOG_ERROR(@"Cannot get decoder codec: %d", pVideoStream->codecpar->codec_id);
      return NULL;
    }

    // This method is only intended to be used for JPEG XL or WebP encoded images. As only these
    // formats have been tested, refuse to process other formats.
    if (pCodec->id != AV_CODEC_ID_JPEGXL && pCodec->id != AV_CODEC_ID_WEBP) {
      LOG_ERROR(@"Unexpected encoding: %s (%d)", pCodec->name, pCodec->id);
      return NULL;
    }

    pCodecCtx = avcodec_alloc_context3(pCodec);
    if (!pCodecCtx) {
      LOG_ERROR(@"Cannot alloc codec context: %s (%d)", pCodec->name, pCodec->id);
      return NULL;
    }
    avcodec_parameters_to_context(pCodecCtx, pVideoStream->codecpar);
    if (pCodecCtx->pix_fmt < 0 || pCodecCtx->pix_fmt >= AV_PIX_FMT_NB) {
      LOG_ERROR(@"Invalid pixel format: %d", pCodecCtx->pix_fmt);
      return NULL;
    }

    // Permit use of multiple threads for decoding. By default thread count is set to one which
    // disables use of multiple threads. Setting it to zero allows the codec to use multiple
    // threads. This is only done if the codec has the capability of using multiple threads for
    // decoding an individual frame as testing showed the WebP codec, which does not have this
    // capability, reacted badly to being given permission to use multiple threads. When this
    // property was set to anything other than one WebP decoding failed with "Resource temporarily
    // unavailable". The JPEG XL codec has this capability and will take advantage of multiple
    // threads. Testing on a MacBook Pro with the M1 Max chip showed a 40% reduction in the time to
    // decode a JPEG XL screenshot of a 4K video when using multiple threads. Normally speed of
    // decoding is not an issue, however mpv provides screenshot options that control the encoding
    // compression and quality. Changing these settings can result in the creation of screenshots
    // that take multiple seconds to decode. The thread count must be set before opening the codec.
    if (pCodec->capabilities & AV_CODEC_CAP_OTHER_THREADS) {
      pCodecCtx->thread_count = 0;
    }

    ret = avcodec_open2(pCodecCtx, pCodec, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Cannot open codec: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }

    packet = av_packet_alloc();
    ret = av_read_frame(pFormatCtx, packet);
    if (ret < 0) {
      LOG_ERROR(@"Cannot read packet: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }
    if (packet->stream_index != 0) {
      LOG_ERROR(@"Unexpected video stream: %d", packet->stream_index);
      return NULL;
    }

    pFrame = av_frame_alloc();
    if (!pFrame) {
      LOG_ERROR(@"Cannot alloc frame");
      return NULL;
    }

    ret = avcodec_send_packet(pCodecCtx, packet);
    if (ret < 0) {
      LOG_ERROR(@"Cannot send packet: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }
    ret = avcodec_receive_frame(pCodecCtx, pFrame);
    if (ret < 0) {
      LOG_ERROR(@"Cannot receive frame: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }

#if DEBUG
    [FFmpegController logFrame:pCodec:pFrame];
#endif

    // CGImage requires the image frame to be converted to RGBA.
    pFrameRGB = av_frame_alloc();
    if (!pFrameRGB) {
      LOG_ERROR(@"Cannot alloc RGBA frame");
      return NULL;
    }
    pFrameRGB->width = pFrame->width;
    pFrameRGB->height = pFrame->height;

    // Determine the appropriate RGBA pixel format to convert to.
    CGBitmapInfo bitmapInfo;
    switch (pFrame->format) {
      default:
        // If this message is logged then the situation needs to be investigated to determine the
        // correct conversion. Fall through and treat this as a SDR image.
        LOG_WARN(@"Unexpected pixel format: %s (%d)", av_get_pix_fmt_name(pFrame->format),
             pFrame->format);
      case AV_PIX_FMT_ARGB: // WebP with screenshot-webp-lossless mpv option enabled.
      case AV_PIX_FMT_RGB24: // JPEG XL SDR video.
      case AV_PIX_FMT_RGBA64LE: // JPEG XL SDR video.
      case AV_PIX_FMT_YUV420P: // WebP default.
        pFrameRGB->format = AV_PIX_FMT_RGBA;
        bitmapInfo = (CGBitmapInfo)kCGImageAlphaPremultipliedLast;
        break;
      case AV_PIX_FMT_RGB48LE: // JPEG XL HDR video.
        // Workaround missing FFmpeg 6.0 scalar capabilities. As per Apple EDR requires using 16 bit
        // floating point components in the image bit map. Therefore we want the scalar to convert
        // the frame to the AV_PIX_FMT_RGBAF16LE pixel format. However when that was specified the
        // call to sws_getContext returned NULL. The scalar printed the message "rgbaf16le is not
        // supported as output pixel format" to the console. As a workaround we convert to
        // AV_PIX_FMT_RGBA64LE and then convert the components to floating point.
        pFrameRGB->format = AV_PIX_FMT_RGBA64LE;
        bitmapInfo = (CGBitmapInfo)kCGImageByteOrder16Little | (CGBitmapInfo)kCGImageAlphaPremultipliedLast |
            (CGBitmapInfo)kCGBitmapFloatComponents;
    }

    // Determine required buffer size and allocate the buffer.
    const int size = av_image_get_buffer_size(pFrameRGB->format, pFrame->width, pFrame->height, 1);
    pFrameRGBBuffer = (uint8_t *)av_malloc(size);
    if (!pFrameRGBBuffer) {
      LOG_ERROR(@"Cannot alloc RGBA buffer");
      return NULL;
    }

    // Assign appropriate parts of buffer to image planes in pFrameRGB.
    ret = av_image_fill_arrays(pFrameRGB->data, pFrameRGB->linesize, pFrameRGBBuffer,
        pFrameRGB->format, pFrameRGB->width, pFrameRGB->height, 1);
    if (ret < 0) {
      LOG_ERROR(@"Cannot fill data for RGBA frame: %s (%d)", av_err2str(ret), ret);
      return NULL;
    }

    // Convert the image frame to RGBA using the FFmpeg scaler.
    swsContext = sws_getContext(pFrame->width, pFrame->height, pFrame->format,
        pFrameRGB->width, pFrameRGB->height, pFrameRGB->format, SWS_BILINEAR, NULL, NULL, NULL);
    if (!swsContext) {
      LOG_ERROR(@"Cannot alloc sws context");
      return NULL;
    }
    sws_scale(swsContext, (const uint8_t* const *)pFrame->data, pFrame->linesize, 0, pFrame->height,
        pFrameRGB->data, pFrameRGB->linesize);

    // Obtain information about the pixel format that is needed to create the bitmap image.
    const AVPixFmtDescriptor *pixFmtDesc = av_pix_fmt_desc_get(pFrameRGB->format);
    if (!pixFmtDesc){
      LOG_ERROR(@"Cannot get descriptor for pixel format: %s (%d)",
            av_get_pix_fmt_name(pFrameRGB->format), pFrameRGB->format);
      return NULL;
    }
    const int bitsPerPixel = av_get_bits_per_pixel(pixFmtDesc);
    const int bitsPerComponent = bitsPerPixel / pixFmtDesc->nb_components;
    const int bytesPerPixel = bitsPerPixel / 8;

    if (pFrameRGB->format == AV_PIX_FMT_RGBA64LE) {
      const int bytesPerComponent = bitsPerComponent / 8;

      // Each row of pixels in memory may contain extra padding for performance reasons. The
      // linesize gives the actual number of bytes each row consumes in the frame buffer.
      const int strideInBytes = pFrameRGB->linesize[0];

      // Apply the second part of the workaround for the FFmpeg scalar not supporting conversion to
      // the pixel format AV_PIX_FMT_RGBAF16LE. Convert the pixel components to short floating point
      // values. This is an in-place conversion, which is supported by vImageConvert_16Uto16F, so
      // only one buffer is used.
      const vImage_Buffer buffer = {.width = pFrameRGB->width * bytesPerPixel / bytesPerComponent,
        .height = pFrameRGB->height, .rowBytes = strideInBytes, .data = pFrameRGB->data[0]};
      const vImage_Error error = vImageConvert_16Uto16F(&buffer, &buffer, kvImageNoFlags);
      if (error != kvImageNoError) {
        LOG_ERROR(@"Method vImageConvert_16Uto16F failed: %ld", error);
        return NULL;
      }
    }

    // Determine the color space to use for the image.
    switch (pFrame->color_primaries) {
      default:
        // If this message is logged then the situation needs to be investigated to determine the
        // correct color space. Fall through and treat this as a SDR image.
        LOG_WARN(@"Unexpected color primaries: %s (%d)",
             av_color_primaries_name(pFrame->color_primaries), pFrame->color_primaries);
      case AVCOL_PRI_UNSPECIFIED:
      case AVCOL_PRI_BT709:
        cgColorSpace = CGColorSpaceCreateDeviceRGB();
        break;
      case AVCOL_PRI_BT2020:
        switch (pFrame->color_trc) {
          default:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2020);
            break;
          case AVCOL_TRC_ARIB_STD_B67:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_HLG);
            break;
          case AVCOL_TRC_SMPTE2084:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_PQ);
        }
        break;
      case AVCOL_PRI_SMPTE432:
        switch (pFrame->color_trc) {
          default:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
            break;
          case AVCOL_TRC_ARIB_STD_B67:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3_HLG);
            break;
          case AVCOL_TRC_SMPTE2084:
            cgColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3_PQ);
        }
    }
    if (!cgColorSpace) {
      LOG_ERROR(@"Cannot create color space");
      return NULL;
    }

#if DEBUG
    LOG_DEBUG(@"Selected %s color space for bitmap image",
        CFStringGetCStringPtr(CGColorSpaceCopyName(cgColorSpace), CFStringGetSystemEncoding()));
    LOG_DEBUG(@"Creating bitmap image with %d bits per component and %d bytes per pixel",
        bitsPerComponent, bytesPerPixel);
#endif

    cgContext = CGBitmapContextCreate(pFrameRGB->data[0], pFrameRGB->width, pFrameRGB->height,
        bitsPerComponent, pFrameRGB->width * bytesPerPixel, cgColorSpace, (CGBitmapInfo)bitmapInfo);
    if (!cgContext) {
      LOG_ERROR(@"Cannot create bitmap context");
      return NULL;
    }
    cgImage = CGBitmapContextCreateImage(cgContext);
    if (!cgImage) {
      LOG_ERROR(@"Cannot create bitmap image");
      return NULL;
    }

    NSImage *image = [[NSImage alloc] initWithCGImage:cgImage size: NSZeroSize];
    if (!image) {
      LOG_ERROR(@"Cannot create image");
    }
    return image;
  }
  @finally {
    // All of these methods accept null, no need to check if the object was allocated.
    CGImageRelease(cgImage);
    CGContextRelease(cgContext);
    CGColorSpaceRelease(cgColorSpace);
    sws_freeContext(swsContext);
    av_freep(&pFrameRGBBuffer);
    av_frame_free(&pFrameRGB);
    av_frame_free(&pFrame);
    av_packet_free(&packet);
    avcodec_free_context(&pCodecCtx);
    avformat_close_input(&pFormatCtx);
  }
}

// MARK: - Media Artwork

+ (NSImage *)readArtworkFromURL:(nonnull NSURL *)url
{
  AVFormatContext *pFormatCtx = NULL;

  @try {
    int ret = avformat_open_input(&pFormatCtx, url.fileSystemRepresentation, NULL, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to open file %@ when searching for artwork: %s (%d)", url, av_err2str(ret), ret);
      return NULL;
    }

    ret = avformat_find_stream_info(pFormatCtx, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to obtain stream info from file %@ when searching for artwork: %s (%d)",
                url, av_err2str(ret), ret);
      return NULL;
    }

    // Search the streams for one that contains front cover artwork.
    int index = 0;
    AVPacket* packet = NULL;
    for (int i = 0; i < pFormatCtx->nb_streams; i++) {
      AVStream* stream = pFormatCtx->streams[i];

      // For this stream to be cover artwork it must be an attached picture (APIC).
      if ((stream->disposition & AV_DISPOSITION_ATTACHED_PIC) == 0) { continue; }

      // And it must not be a stream of thumbnail images.
      if ((stream->disposition & AV_DISPOSITION_TIMED_THUMBNAILS) != 0) { continue; }

      // If a stream passes these two checks mpv identifies it as album art. To match up with mpv
      // this is all IINA checks as well. ID3v2 defines picture types, but I did not find any code
      // in mpv checking to confirm the image is marked as front cover art. The list of picture
      // types can be found here: https://id3.org/id3v2.3.0#Attached_picture

      // Found front cover artwork.
      index = i;
      packet = &stream->attached_pic;
      break;
    }

    if (!packet) {
      return NULL;
    }

    // Form an image from the stream's data.
    LOG_DEBUG(@"Creating an image from stream %d using %d bytes", index, packet->size);
    NSData *data = [[NSData alloc] initWithBytes:packet->data length:packet->size];
    NSImage *image = [[NSImage alloc] initWithData:data];
    if (!image) {
      LOG_ERROR(@"Cannot create image from artwork for file: %@", url);
    }
    return image;
  }
  @finally {
    avformat_close_input(&pFormatCtx);
  }
}

// MARK: - Subtitle Conversion

+ (BOOL)canConvertSubtitleToSRTWithCodecName:(nonnull NSString *)codecName
{
  const AVCodecDescriptor *descriptor = avcodec_descriptor_get_by_name(codecName.UTF8String);
  return descriptor && descriptor->type == AVMEDIA_TYPE_SUBTITLE &&
    (descriptor->props & AV_CODEC_PROP_TEXT_SUB) != 0;
}

+ (BOOL)convertSubtitleToSRTFromFile:(nonnull NSString *)file
                         streamIndex:(int)streamIndex
                        toOutputPath:(nonnull NSString *)outputPath
{
  AVFormatContext *pInputCtx = NULL;
  AVFormatContext *pOutputCtx = NULL;
  AVCodecContext *pDecoderCtx = NULL;
  AVCodecContext *pEncoderCtx = NULL;
  AVPacket *pInputPacket = NULL;
  AVPacket *pOutputPacket = NULL;
  uint8_t *encodedBuffer = NULL;
  BOOL wroteSubtitle = NO;

  @try {
    int ret = avformat_open_input(&pInputCtx, file.fileSystemRepresentation, NULL, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to open subtitle source: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    ret = avformat_find_stream_info(pInputCtx, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to find subtitle stream info: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    if (streamIndex < 0) {
      streamIndex = av_find_best_stream(pInputCtx, AVMEDIA_TYPE_SUBTITLE, -1, -1, NULL, 0);
    }
    if (streamIndex < 0 || streamIndex >= (int)pInputCtx->nb_streams) {
      LOG_ERROR(@"Invalid stream index %d (file has %d streams)", streamIndex, pInputCtx->nb_streams);
      return NO;
    }

    AVStream *pInputStream = pInputCtx->streams[streamIndex];
    if (pInputStream->codecpar->codec_type != AVMEDIA_TYPE_SUBTITLE) {
      LOG_ERROR(@"Stream %d is not a subtitle stream", streamIndex);
      return NO;
    }

    const AVCodecDescriptor *inputDescriptor = avcodec_descriptor_get(pInputStream->codecpar->codec_id);
    if (!inputDescriptor || (inputDescriptor->props & AV_CODEC_PROP_TEXT_SUB) == 0) {
      LOG_ERROR(@"Subtitle stream %d is not text-based and cannot be converted to SRT", streamIndex);
      return NO;
    }

    const AVCodec *decoder = avcodec_find_decoder(pInputStream->codecpar->codec_id);
    const AVCodec *encoder = avcodec_find_encoder(AV_CODEC_ID_SUBRIP);
    if (!decoder || !encoder) {
      LOG_ERROR(@"Failed to find subtitle decoder or SubRip encoder");
      return NO;
    }

    pDecoderCtx = avcodec_alloc_context3(decoder);
    pEncoderCtx = avcodec_alloc_context3(encoder);
    if (!pDecoderCtx || !pEncoderCtx) {
      LOG_ERROR(@"Failed to allocate subtitle codec context");
      return NO;
    }

    ret = avcodec_parameters_to_context(pDecoderCtx, pInputStream->codecpar);
    if (ret < 0) {
      LOG_ERROR(@"Failed to configure subtitle decoder: %s (%d)", av_err2str(ret), ret);
      return NO;
    }
    pDecoderCtx->pkt_timebase = pInputStream->time_base;
    ret = avcodec_open2(pDecoderCtx, decoder, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to open subtitle decoder: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    // FFmpeg represents decoded text subtitles internally as ASS dialogue. Its SubRip encoder
    // therefore needs an ASS header even when the source is SRT, WebVTT or mov_text. Text subtitle
    // decoders normally generate a suitable header when they are opened, so preserve it. Keep a
    // neutral fallback for demuxers that do not provide one; without this, avcodec_open2() fails
    // with AVERROR_INVALIDDATA before the first subtitle can be converted.
    if (pDecoderCtx->subtitle_header && pDecoderCtx->subtitle_header_size > 0) {
      pEncoderCtx->subtitle_header = av_memdup(pDecoderCtx->subtitle_header,
                                               pDecoderCtx->subtitle_header_size);
      pEncoderCtx->subtitle_header_size = pDecoderCtx->subtitle_header_size;
    } else {
      static const char defaultASSHeader[] =
        "[Script Info]\n"
        "ScriptType: v4.00+\n"
        "PlayResX: 384\n"
        "PlayResY: 288\n"
        "\n"
        "[V4+ Styles]\n"
        "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, "
        "BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, "
        "BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n"
        "Style: Default,Arial,16,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,"
        "100,100,0,0,1,1,0,2,10,10,10,1\n"
        "\n"
        "[Events]\n"
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n";
      pEncoderCtx->subtitle_header_size = (int)strlen(defaultASSHeader);
      pEncoderCtx->subtitle_header = av_memdup(defaultASSHeader,
                                               pEncoderCtx->subtitle_header_size);
    }
    if (!pEncoderCtx->subtitle_header) {
      LOG_ERROR(@"Failed to allocate the subtitle style header");
      return NO;
    }

    pEncoderCtx->time_base = (AVRational){1, 1000};
    ret = avcodec_open2(pEncoderCtx, encoder, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to open SubRip encoder: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    // Force the SubRip muxer instead of trusting the caller-provided extension.
    ret = avformat_alloc_output_context2(&pOutputCtx, NULL, "srt", outputPath.fileSystemRepresentation);
    if (ret < 0 || !pOutputCtx) {
      LOG_ERROR(@"Failed to create SRT output context: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    AVStream *pOutputStream = avformat_new_stream(pOutputCtx, NULL);
    if (!pOutputStream) {
      LOG_ERROR(@"Failed to create SRT output stream");
      return NO;
    }

    ret = avcodec_parameters_from_context(pOutputStream->codecpar, pEncoderCtx);
    if (ret < 0) {
      LOG_ERROR(@"Failed to configure SRT output stream: %s (%d)", av_err2str(ret), ret);
      return NO;
    }
    pOutputStream->time_base = pEncoderCtx->time_base;
    av_dict_copy(&pOutputStream->metadata, pInputStream->metadata, 0);

    // Open output file
    if (!(pOutputCtx->oformat->flags & AVFMT_NOFILE)) {
      ret = avio_open(&pOutputCtx->pb, outputPath.fileSystemRepresentation, AVIO_FLAG_WRITE);
      if (ret < 0) {
        LOG_ERROR(@"Failed to open SRT output file: %s (%d)", av_err2str(ret), ret);
        return NO;
      }
    }

    // Write file header
    ret = avformat_write_header(pOutputCtx, NULL);
    if (ret < 0) {
      LOG_ERROR(@"Failed to write output header: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    pInputPacket = av_packet_alloc();
    pOutputPacket = av_packet_alloc();
    encodedBuffer = av_malloc(1024 * 1024);
    if (!pInputPacket || !pOutputPacket || !encodedBuffer) {
      LOG_ERROR(@"Failed to allocate buffers for subtitle conversion");
      return NO;
    }

    while (av_read_frame(pInputCtx, pInputPacket) >= 0) {
      if (pInputPacket->stream_index == streamIndex) {
        AVSubtitle subtitle = {0};
        int gotSubtitle = 0;
        ret = avcodec_decode_subtitle2(pDecoderCtx, &subtitle, &gotSubtitle, pInputPacket);
        if (ret < 0) {
          LOG_WARN(@"Failed to decode subtitle packet: %s (%d)", av_err2str(ret), ret);
        } else if (gotSubtitle) {
          int encodedSize = avcodec_encode_subtitle(pEncoderCtx, encodedBuffer, 1024 * 1024, &subtitle);
          if (encodedSize < 0) {
            LOG_WARN(@"Failed to encode subtitle as SRT: %s (%d)", av_err2str(encodedSize), encodedSize);
          } else if (encodedSize > 0) {
            ret = av_new_packet(pOutputPacket, encodedSize);
            if (ret < 0) {
              avsubtitle_free(&subtitle);
              LOG_ERROR(@"Failed to allocate encoded subtitle packet: %s (%d)", av_err2str(ret), ret);
              return NO;
            }
            memcpy(pOutputPacket->data, encodedBuffer, encodedSize);
            int64_t startTime = subtitle.pts;
            if (startTime == AV_NOPTS_VALUE && pInputPacket->pts != AV_NOPTS_VALUE) {
              startTime = av_rescale_q(pInputPacket->pts, pInputStream->time_base, AV_TIME_BASE_Q);
            }
            if (startTime == AV_NOPTS_VALUE) {
              startTime = 0;
            }
            startTime += (int64_t)subtitle.start_display_time * 1000;
            pOutputPacket->pts = av_rescale_q(startTime, AV_TIME_BASE_Q, pOutputStream->time_base);
            pOutputPacket->dts = pOutputPacket->pts;
            pOutputPacket->duration = av_rescale_q(
              subtitle.end_display_time - subtitle.start_display_time,
              (AVRational){1, 1000},
              pOutputStream->time_base
            );
            pOutputPacket->stream_index = pOutputStream->index;
            ret = av_interleaved_write_frame(pOutputCtx, pOutputPacket);
            av_packet_unref(pOutputPacket);
            if (ret < 0) {
              avsubtitle_free(&subtitle);
              LOG_ERROR(@"Failed to write SRT subtitle packet: %s (%d)", av_err2str(ret), ret);
              return NO;
            }
            wroteSubtitle = YES;
          }
          avsubtitle_free(&subtitle);
        }
      }
      av_packet_unref(pInputPacket);
    }

    ret = av_write_trailer(pOutputCtx);
    if (ret < 0) {
      LOG_ERROR(@"Failed to write output trailer: %s (%d)", av_err2str(ret), ret);
      return NO;
    }

    if (!wroteSubtitle) {
      LOG_ERROR(@"Subtitle stream %d did not contain any text cues", streamIndex);
      return NO;
    }
    LOG_DEBUG(@"Successfully converted subtitle stream %d to SRT at %@", streamIndex, outputPath);
    return wroteSubtitle;
  }
  @finally {
    av_freep(&encodedBuffer);
    av_packet_free(&pOutputPacket);
    av_packet_free(&pInputPacket);
    avcodec_free_context(&pEncoderCtx);
    avcodec_free_context(&pDecoderCtx);
    if (pOutputCtx) {
      if (pOutputCtx->pb && !(pOutputCtx->oformat->flags & AVFMT_NOFILE)) {
        avio_closep(&pOutputCtx->pb);
      }
      avformat_free_context(pOutputCtx);
    }
    if (pInputCtx) {
      avformat_close_input(&pInputCtx);
    }
  }
}

// MARK: - Logging

#if DEBUG
/// Log details about the given decoded frame.
/// - Parameters:
///   - pCodec: The codec that decoded the frame.
///   - pFrame: The decoded frame to log.
+ (void)logFrame:(const AVCodec *)pCodec
                :(const AVFrame *)pFrame
{
  LOG_DEBUG(@"Decoded %s frame", pCodec->long_name);
  LOG_DEBUG(@"Pixel format: %s (%d)", av_get_pix_fmt_name(pFrame->format), pFrame->format);
  LOG_DEBUG(@"Color range: %s (%d)", av_color_range_name(pFrame->color_range), pFrame->color_range);
  LOG_DEBUG(@"Color primaries: %s (%d)", av_color_primaries_name(pFrame->color_primaries), pFrame->color_primaries);
  LOG_DEBUG(@"Color transfer: %s (%d)", av_color_transfer_name(pFrame->color_trc), pFrame->color_trc);
  LOG_DEBUG(@"Color space: %s (%d)", av_color_space_name(pFrame->colorspace), pFrame->colorspace);
  LOG_DEBUG(@"Width: %d", pFrame->width);
  LOG_DEBUG(@"Height: %d", pFrame->height);
}
#endif

@end
