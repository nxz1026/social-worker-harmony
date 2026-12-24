import { speechRecognizer } from '@kit.CoreSpeechKit';
import { media } from '@kit.MediaKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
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
  private recordPath: string = '';
  private sessionId: string = '';
  private collectedText: string = '';
  private usingServerFallback: boolean = false;
  private isListening: boolean = false;
  private onPartial: ((text: string) => void) | null = null;

  static getInstance(): VoiceService {
    if (VoiceService.instance === null) {
      VoiceService.instance = new VoiceService();
    }
    return VoiceService.instance;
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

  async start(context: common.Context, onPartial: (text: string) => void): Promise<void> {
    if (this.isListening) {
      return;
    }
    this.onPartial = onPartial;
    this.collectedText = '';
    this.isListening = true;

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
    const file = fs.openSync(this.recordPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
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
      url: `fd://${file.fd}`,
    };
    await this.recorder.prepare(cfg);
    await this.recorder.start();
  }

  async stop(): Promise<VoiceResult> {
    if (!this.isListening) {
      return { text: '', engine: 'core_speech_kit' };
    }
    this.isListening = false;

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

    if (this.recordPath.length > 0 && fs.accessSync(this.recordPath)) {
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
    return { text: '', engine: 'server_whisper' };
  }
}
