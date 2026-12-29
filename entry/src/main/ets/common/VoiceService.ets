import { speechRecognizer } from '@kit.CoreSpeechKit';
import { media } from '@kit.MediaKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { ApiClient } from './ApiClient';
import { TelemetryService } from './TelemetryService';

export interface VoiceResult {
  text: string;
  engine: 'core_speech_kit' | 'server_whisper';
}

/**
 * 双通道语音识别服务：
 * 1) 主通道：鸿蒙原生 Core Speech Kit（中文端侧低延迟）
 * 2) 兜底通道：AVRecorder 录 .m4a 后走服务端 POST /api/sw/transcribe（faster-whisper）
 */
export class VoiceService {
  private static instance: VoiceService | null = null;
  private asrEngine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private recorder: media.AVRecorder | null = null;
  private recordFile: fs.File | null = null;
  private recordPath: string = '';
  private sessionId: string = '';
  private collectedText: string = '';
  private usingServerFallback: boolean = false;
  private isListening: boolean = false;
  private onPartial: ((text: string) => void) | null = null;
  private onErrorCb: ((msg: string) => void) | null = null;

  static getInstance(): VoiceService {
    if (VoiceService.instance === null) {
      VoiceService.instance = new VoiceService();
    }
    return VoiceService.instance;
  }

  private async ensureMicPermission(context: common.Context): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      const tokenId = bundleInfo.appInfo.accessTokenId;
      const status = await atManager.checkAccessToken(tokenId, 'ohos.permission.MICROPHONE');
      if (status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
      const permissions: Array<Permissions> = ['ohos.permission.MICROPHONE'];
      const result = await atManager.requestPermissionsFromUser(
        context as common.UIAbilityContext,
        permissions
      );
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (e) {
      const err = e as Error;
      TelemetryService.getInstance().log('warn', 'voice', `麦克风权限检查异常: ${err.message}`);
      return false;
    }
  }

  private closeRecordFile(): void {
    if (this.recordFile !== null) {
      try {
        fs.closeSync(this.recordFile);
      } catch {
        // 忽略关闭异常
      }
      this.recordFile = null;
    }
  }

  private async cleanupRecorder(): Promise<void> {
    if (this.recorder !== null) {
      try {
        await this.recorder.release();
      } catch {
        // 忽略释放异常
      }
      this.recorder = null;
    }
    this.closeRecordFile();
    if (this.recordPath.length > 0) {
      try {
        if (fs.accessSync(this.recordPath)) {
          fs.unlinkSync(this.recordPath);
        }
      } catch {
        // 忽略临时文件清理异常
      }
      this.recordPath = '';
    }
  }

  private async ensureCoreSpeech(): Promise<boolean> {
    if (this.asrEngine !== null) {
      return true;
    }
    try {
      const initParams: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
      };
      this.asrEngine = await speechRecognizer.createEngine(initParams);
      this.asrEngine.setListener({
        onStart: (_sessionId: string, _eventMessage: string) => {},
        onEvent: (_sessionId: string, _eventCode: number, _eventMessage: string) => {},
        onResult: (_sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (result && result.result) {
            this.collectedText = result.result;
            if (this.onPartial !== null) {
              this.onPartial(this.collectedText);
            }
          }
        },
        onComplete: (_sessionId: string, _eventMessage: string) => {},
        onError: (_sessionId: string, errorCode: number, errorMessage: string) => {
          TelemetryService.getInstance().log('warn', 'voice', `CoreSpeech 异常 ${errorCode}: ${errorMessage}`);
          if (this.onErrorCb !== null) {
            this.onErrorCb(errorMessage);
          }
        },
      });
      return true;
    } catch (e) {
      const err = e as Error;
      TelemetryService.getInstance().log('warn', 'voice', `CoreSpeech 不可用，切换服务端兜底: ${err.message}`);
      this.asrEngine = null;
      return false;
    }
  }

  async start(
    context: common.Context,
    onPartial: (text: string) => void,
    onError?: (msg: string) => void
  ): Promise<void> {
    if (this.isListening) {
      return;
    }
    const granted = await this.ensureMicPermission(context);
    if (!granted) {
      throw new Error('未授予麦克风权限，请在系统设置中开启');
    }
    this.onPartial = onPartial;
    this.onErrorCb = onError !== undefined ? onError : null;
    this.collectedText = '';
    this.isListening = true;

    try {
      const ok = await this.ensureCoreSpeech();
      if (ok && this.asrEngine !== null) {
        this.usingServerFallback = false;
        this.sessionId = `sw_${Date.now()}`;
        try {
          const audioParam: speechRecognizer.AudioInfo = {
            audioType: 'pcm',
            sampleRate: 16000,
            soundChannel: 1,
            sampleBit: 16,
          };
          const extraParam: Record<string, Object> = {
            recognitionMode: 0,
            vadBegin: 2000,
            vadEnd: 5000,
            maxAudioDuration: 60000,
          };
          this.asrEngine.startListening({
            sessionId: this.sessionId,
            audioInfo: audioParam,
            extraParams: extraParam,
          });
          return;
        } catch (e) {
          const err = e as Error;
          TelemetryService.getInstance().log('warn', 'voice', `CoreSpeech 启动失败，回退录音上传: ${err.message}`);
        }
      }

      // 兜底通道：AVRecorder 录 .m4a
      this.usingServerFallback = true;
      this.recordPath = `${context.cacheDir}/asr_${Date.now()}.m4a`;
      this.recordFile = fs.openSync(this.recordPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
      this.recorder = await media.createAVRecorder();
      const profile: media.AVRecorderProfile = {
        audioBitrate: 64000,
        audioChannels: 1,
        audioCodec: media.CodecMimeType.AUDIO_AAC,
        audioSampleRate: 16000,
        fileFormat: media.ContainerFormatType.CFT_MPEG_4A,
      };
      const cfg: media.AVRecorderConfig = {
        audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
        profile,
        url: `fd://${this.recordFile.fd}`,
      };
      await this.recorder.prepare(cfg);
      await this.recorder.start();
    } catch (e) {
      await this.cleanupRecorder();
      this.isListening = false;
      this.onPartial = null;
      this.onErrorCb = null;
      throw e;
    }
  }

  async stop(): Promise<VoiceResult> {
    if (!this.isListening) {
      return { text: '', engine: 'core_speech_kit' };
    }
    this.isListening = false;
    this.onPartial = null;
    this.onErrorCb = null;

    if (!this.usingServerFallback && this.asrEngine !== null) {
      try {
        this.asrEngine.finish(this.sessionId);
      } catch {
        // 忽略结束异常
      }
      const text = this.collectedText.trim();
      return { text, engine: 'core_speech_kit' };
    }

    if (this.recorder !== null) {
      try {
        await this.recorder.stop();
        await this.recorder.release();
      } catch {
        // 忽略释放异常
      }
      this.recorder = null;
    }

    try {
      this.closeRecordFile();
      let recordExists = false;
      if (this.recordPath.length > 0) {
        try {
          recordExists = fs.accessSync(this.recordPath);
        } catch {
          recordExists = false;
        }
      }
      if (recordExists) {
        try {
          const text = await ApiClient.getInstance().transcribeAudioFile('voice.m4a', this.recordPath);
          return { text, engine: 'server_whisper' };
        } finally {
          try {
            fs.unlinkSync(this.recordPath);
          } catch {
            // 忽略临时文件清理异常
          }
          this.recordPath = '';
        }
      }
      this.recordPath = '';
      return { text: '', engine: 'server_whisper' };
    } finally {
      this.closeRecordFile();
    }
  }

  shutdown(): void {
    if (this.asrEngine !== null) {
      const engine = this.asrEngine;
      this.asrEngine = null;
      try {
        engine.shutdown().catch(() => {});
      } catch {
        // 忽略释放异常
      }
    }
    if (this.recorder !== null) {
      const rec = this.recorder;
      this.recorder = null;
      try {
        rec.release().catch(() => {});
      } catch {
        // 忽略释放异常
      }
    }
    this.closeRecordFile();
    if (this.recordPath.length > 0) {
      try {
        if (fs.accessSync(this.recordPath)) {
          fs.unlinkSync(this.recordPath);
        }
      } catch {
        // 忽略临时文件清理异常
      }
      this.recordPath = '';
    }
    this.isListening = false;
    this.usingServerFallback = false;
    this.onPartial = null;
    this.onErrorCb = null;
  }
}
