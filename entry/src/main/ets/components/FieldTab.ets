import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { VoiceService } from '../common/VoiceService';
import { ActivityItem, ProjectItem } from '../common/Models';

@Component
export struct FieldTab {
  @Link activeProject: string;
  @Link activeActivity: string;
  @Link pendingCount: number;
  @State projects: ProjectItem[] = [];
  @State activities: ActivityItem[] = [];
  @State noteText: string = '';
  @State listening: boolean = false;
  @State busy: boolean = false;
  @State showPicker: boolean = false;

  aboutToAppear(): void {
    this.loadProjects();
    this.pendingCount = OfflineQueue.getInstance().count();
  }

  private todayStr(): string {
    const d = new Date();
    const mm = `${d.getMonth() + 1}`.padStart(2, '0');
    const dd = `${d.getDate()}`.padStart(2, '0');
    return `${d.getFullYear()}-${mm}-${dd}`;
  }

  private async loadProjects(): Promise<void> {
    try {
      this.projects = await ApiClient.getInstance().listProjects();
      if (this.activeProject.length > 0) {
        this.activities = await ApiClient.getInstance().listActivities(this.activeProject);
      }
    } catch {
      // 弱网下保留本地上次上下文
    }
  }

  private async selectProject(name: string): Promise<void> {
    this.activeProject = name;
    this.activeActivity = '';
    try {
      this.activities = await ApiClient.getInstance().listActivities(name);
    } catch {
      this.activities = [];
    }
  }

  private async selectActivity(dirName: string): Promise<void> {
    this.activeActivity = dirName;
    this.showPicker = false;
    await AppConfig.getInstance().setActiveContext(this.activeProject, this.activeActivity);
    promptAction.showToast({ message: `已切换至：${dirName}` });
  }

  private copyUriToSandbox(uri: string): string {
    const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    const destPath = OfflineQueue.getInstance().getSandboxPhotoPath('.jpg');
    const dst = fs.openSync(destPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      const buf = new ArrayBuffer(65536);
      let readLen = fs.readSync(src.fd, buf);
      while (readLen > 0) {
        fs.writeSync(dst.fd, buf, { length: readLen });
        readLen = fs.readSync(src.fd, buf);
      }
    } finally {
      fs.closeSync(src);
      fs.closeSync(dst);
    }
    return destPath;
  }

  private async handlePhotoUri(uri: string, index: number = 0): Promise<void> {
    if (this.activeProject.length === 0 || this.activeActivity.length === 0) {
      promptAction.showToast({ message: '请先选择项目和活动' });
      this.showPicker = true;
      return;
    }
    const sandboxPath = this.copyUriToSandbox(uri);
    const fileName = `harmony_${Date.now()}_${index}.jpg`;
    const shotDate = this.todayStr();
    try {
      await ApiClient.getInstance().uploadPhotoFile(
        this.activeProject,
        this.activeActivity,
        fileName,
        sandboxPath,
        shotDate
      );
      try {
        fs.unlinkSync(sandboxPath);
      } catch {
        // 清理临时文件失败不影响上传结果
      }
      promptAction.showToast({ message: '照片已上传并自动归档' });
    } catch (e) {
      const err = e as Error;
      OfflineQueue.getInstance().enqueuePhoto(
        this.activeProject,
        this.activeActivity,
        sandboxPath,
        fileName,
        shotDate,
        err.message
      );
      this.pendingCount = OfflineQueue.getInstance().count();
      promptAction.showToast({ message: '网络不佳，已存入离线队列稍后自动续传' });
    }
  }

  private async takePhoto(): Promise<void> {
    const ctx = getContext(this) as common.Context;
    try {
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK,
      };
      const res = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
      if (res && res.resultUri && res.resultUri.length > 0) {
        await this.handlePhotoUri(res.resultUri, 0);
      }
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `拍照取消或失败：${err.message}` });
    }
  }

  private async pickAlbumPhotos(): Promise<void> {
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const opts = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opts.maxSelectNumber = 9;
      const res = await picker.select(opts);
      const uris = res.photoUris || [];
      for (let i = 0; i < uris.length; i++) {
        await this.handlePhotoUri(uris[i], i);
      }
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `选图取消或失败：${err.message}` });
    }
  }

  private async submitNote(): Promise<void> {
    const content = this.noteText.trim();
    if (content.length === 0) {
      return;
    }
    if (this.activeProject.length === 0 || this.activeActivity.length === 0) {
      promptAction.showToast({ message: '请先选择项目和活动' });
      this.showPicker = true;
      return;
    }
    this.busy = true;
    try {
      await ApiClient.getInstance().addFieldNote(
        this.activeProject,
        this.activeActivity,
        content,
        'harmony_text'
      );
      this.noteText = '';
      promptAction.showToast({ message: '现场速记已保存' });
    } catch (e) {
      const err = e as Error;
      OfflineQueue.getInstance().enqueueNote(this.activeProject, this.activeActivity, content, err.message);
      this.pendingCount = OfflineQueue.getInstance().count();
      this.noteText = '';
      promptAction.showToast({ message: '已暂存离线队列，恢复网络后点重试' });
    } finally {
      this.busy = false;
    }
  }

  private async toggleVoiceNote(): Promise<void> {
    const ctx = getContext(this) as common.Context;
    const vs = VoiceService.getInstance();
    if (!this.listening) {
      this.listening = true;
      await vs.start(ctx, (partial: string) => {
        this.noteText = partial;
      });
    } else {
      this.listening = false;
      try {
        const res = await vs.stop();
        if (res.text.length > 0) {
          this.noteText = this.noteText.length > 0 ? `${this.noteText}\n${res.text}` : res.text;
        }
      } catch (e) {
        const err = e as Error;
        promptAction.showToast({ message: `语音转写失败：${err.message}` });
      }
    }
  }

  private async flushQueue(): Promise<void> {
    this.busy = true;
    try {
      const res = await OfflineQueue.getInstance().flushAll();
      this.pendingCount = res.remaining;
      promptAction.showToast({ message: `已补传 ${res.sent} 项，剩余 ${res.remaining} 项` });
    } finally {
      this.busy = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 8 }) {
          Row() {
            Column({ space: 2 }) {
              Text('当前外勤活动')
                .fontSize(12)
                .fontColor('#6A737D')
              Text(
                this.activeProject.length > 0
                  ? `${this.activeProject} / ${this.activeActivity || '未选活动'}`
                  : '尚未选择项目和活动'
              )
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F2933')
                .maxLines(2)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button(this.showPicker ? '收起' : '切换')
              .height(36)
              .fontSize(14)
              .backgroundColor('#E8F1EE')
              .fontColor('#1D6F5E')
              .borderRadius(10)
              .onClick(() => {
                this.showPicker = !this.showPicker;
                if (this.showPicker) {
                  this.loadProjects();
                }
              })
          }
          .width('100%')

          if (this.showPicker) {
            Column({ space: 8 }) {
              Text('1. 点选项目').fontSize(13).fontColor('#5B6570')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.projects, (p: ProjectItem) => {
                  Button(p.short_name || p.name)
                    .height(34)
                    .fontSize(13)
                    .margin(4)
                    .backgroundColor(this.activeProject === p.name ? '#1D6F5E' : '#F4F6F8')
                    .fontColor(this.activeProject === p.name ? '#FFFFFF' : '#1F2933')
                    .borderRadius(17)
                    .onClick(() => {
                      this.selectProject(p.name);
                    })
                })
              }
              if (this.activities.length > 0) {
                Text('2. 点选活动').fontSize(13).fontColor('#5B6570')
                ForEach(this.activities.slice(0, 20), (a: ActivityItem) => {
                  Button(a.dir || a.dirname || a.name || '')
                    .width('100%')
                    .height(40)
                    .fontSize(14)
                    .backgroundColor(this.activeActivity === (a.dir || a.dirname) ? '#E8F1EE' : '#F4F6F8')
                    .fontColor('#1F2933')
                    .borderRadius(10)
                    .onClick(() => {
                      this.selectActivity(a.dir || a.dirname || a.name || '');
                    })
                })
              }
            }
            .width('100%')
            .padding({ top: 8 })
            .alignItems(HorizontalAlign.Start)
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)

        if (this.pendingCount > 0) {
          Row() {
            Text(`离线待传队列：${this.pendingCount} 项`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#8A5A00')
              .layoutWeight(1)
            Button('一键续传')
              .height(34)
              .fontSize(13)
              .backgroundColor('#D99000')
              .enabled(!this.busy)
              .onClick(() => {
                this.flushQueue();
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FFF7E0')
          .borderRadius(12)
        }

        Row({ space: 12 }) {
          Button('📷 现场拍照上传')
            .layoutWeight(1)
            .height(68)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor('#1D6F5E')
            .borderRadius(14)
            .onClick(() => {
              this.takePhoto();
            })

          Button('🖼 相册多选')
            .layoutWeight(1)
            .height(68)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor('#E8F1EE')
            .fontColor('#1D6F5E')
            .borderRadius(14)
            .onClick(() => {
              this.pickAlbumPhotos();
            })
        }
        .width('100%')

        Column({ space: 10 }) {
          Text('现场速记（文字 / 语音）')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F2933')
          TextArea({ placeholder: '记录到场人数、居民原话、现场要点…', text: this.noteText })
            .height(120)
            .fontSize(15)
            .backgroundColor('#F4F6F8')
            .borderRadius(12)
            .onChange((val: string) => {
              this.noteText = val;
            })
          Row({ space: 10 }) {
            Button(this.listening ? '停止转文字' : '🎤 语音速记')
              .height(44)
              .layoutWeight(1)
              .fontSize(15)
              .backgroundColor(this.listening ? '#D9534F' : '#E8F1EE')
              .fontColor(this.listening ? '#FFFFFF' : '#1D6F5E')
              .borderRadius(12)
              .onClick(() => {
                this.toggleVoiceNote();
              })

            Button('保存速记')
              .height(44)
              .layoutWeight(1)
              .fontSize(15)
              .backgroundColor('#1D6F5E')
              .borderRadius(12)
              .enabled(!this.busy)
              .onClick(() => {
                this.submitNote();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)
      }
      .padding(14)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
