import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { call } from '@kit.TelephonyKit';
import { ApiClient } from '../common/ApiClient';
import { VoiceService } from '../common/VoiceService';
import { PersonItem } from '../common/Models';

@Component
export struct PeopleTab {
  @State query: string = '';
  @State onlyDue: boolean = true;
  @State items: PersonItem[] = [];
  @State loading: boolean = false;
  @State activePersonId: number = 0;
  @State visitNote: string = '';
  @State listening: boolean = false;
  private voiceBaseText: string = '';
  private hostContext: common.Context | null = null;

  aboutToAppear(): void {
    this.hostContext = getContext(this) as common.Context;
    this.refresh();
  }

  aboutToDisappear(): void {
    if (this.listening) {
      this.listening = false;
      VoiceService.getInstance().stop().catch(() => {});
    }
  }

  private async refresh(): Promise<void> {
    this.loading = true;
    try {
      const list = await ApiClient.getInstance().listPeople(this.query, this.onlyDue);
      this.items = Array.isArray(list) ? list : [];
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `加载居民失败：${err.message}` });
    } finally {
      this.loading = false;
    }
  }

  private async callPerson(p: PersonItem): Promise<void> {
    try {
      if (!call.hasVoiceCapability()) {
        promptAction.showToast({ message: '当前设备不支持语音拨号' });
        return;
      }
      const phone = await ApiClient.getInstance().revealPersonPhone(p.id);
      if (phone.length === 0) {
        promptAction.showToast({ message: '未登记电话号码' });
        return;
      }
      await call.makeCall(phone);
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `无法拨号：${err.message}` });
    }
  }

  private async stopVoiceSilently(): Promise<void> {
    if (!this.listening) {
      return;
    }
    this.listening = false;
    try {
      await VoiceService.getInstance().stop();
    } catch {
      // 切换居民或销毁时静默释放录音
    }
  }

  private async toggleVoiceNote(): Promise<void> {
    const ctx = this.hostContext ? this.hostContext : (getContext(this) as common.Context);
    const vs = VoiceService.getInstance();
    if (!this.listening) {
      this.voiceBaseText = this.visitNote.trim();
      this.listening = true;
      try {
        await vs.start(
          ctx,
          (partial: string) => {
            if (!this.listening) {
              return;
            }
            const cleaned = partial.trim();
            this.visitNote = this.voiceBaseText.length > 0 && cleaned.length > 0
              ? `${this.voiceBaseText}\n${cleaned}`
              : (cleaned.length > 0 ? cleaned : this.voiceBaseText);
          },
          (msg: string) => {
            this.listening = false;
            promptAction.showToast({ message: `语音异常：${msg}` });
          }
        );
      } catch (e) {
        this.listening = false;
        const err = e as Error;
        promptAction.showToast({ message: `无法启动语音：${err.message}` });
      }
    } else {
      this.listening = false;
      try {
        const res = await vs.stop();
        const finalText = res.text.trim();
        if (finalText.length > 0) {
          this.visitNote = this.voiceBaseText.length > 0
            ? `${this.voiceBaseText}\n${finalText}`
            : finalText;
        }
      } catch (e) {
        const err = e as Error;
        promptAction.showToast({ message: `语音转写失败：${err.message}` });
      }
    }
  }

  private async saveVisitNote(personId: number): Promise<void> {
    if (this.listening) {
      await this.stopVoiceSilently();
    }
    const content = this.visitNote.trim();
    if (content.length === 0) {
      return;
    }
    try {
      await ApiClient.getInstance().addPersonNote(personId, content);
      this.visitNote = '';
      this.voiceBaseText = '';
      this.activePersonId = 0;
      promptAction.showToast({ message: '走访记录已保存' });
      this.refresh();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `保存失败：${err.message}` });
    }
  }

  private async toggleVisitEditor(personId: number): Promise<void> {
    if (this.listening) {
      await this.stopVoiceSilently();
    }
    if (this.activePersonId === personId) {
      this.activePersonId = 0;
    } else {
      this.activePersonId = personId;
      this.visitNote = '';
      this.voiceBaseText = '';
    }
  }

  build() {
    Column({ space: 10 }) {
      Column({ space: 8 }) {
        Text('居民走访')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#222926')
          .width('100%')

        Row({ space: 8 }) {
          TextInput({ placeholder: '搜索姓名、楼栋或尾号 4 位…', text: this.query })
            .layoutWeight(1)
            .height(42)
            .fontSize(14)
            .backgroundColor('#F3EFE8')
            .borderRadius(10)
            .onChange((val: string) => {
              this.query = val;
            })
          Button('搜索')
            .height(42)
            .fontSize(14)
            .backgroundColor('#2F7D6D')
            .fontColor('#FFFFFF')
            .borderRadius(10)
            .onClick(() => {
              this.refresh();
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          Button('待回访')
            .height(34)
            .fontSize(13)
            .backgroundColor(this.onlyDue ? '#2F7D6D' : '#F3EFE8')
            .fontColor(this.onlyDue ? '#FFFFFF' : '#6C726D')
            .borderRadius(17)
            .onClick(() => {
              this.onlyDue = true;
              this.refresh();
            })
          Button('全部居民')
            .height(34)
            .fontSize(13)
            .backgroundColor(!this.onlyDue ? '#2F7D6D' : '#F3EFE8')
            .fontColor(!this.onlyDue ? '#FFFFFF' : '#6C726D')
            .borderRadius(17)
            .onClick(() => {
              this.onlyDue = false;
              this.refresh();
            })
        }
      }
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .backgroundColor('#FFFFFF')

      if (this.items.length === 0 && !this.loading) {
        Column() {
          Blank().height(60)
          Text(this.onlyDue ? '今日暂无待回访居民' : '未查到匹配的居民记录')
            .fontSize(15)
            .fontColor('#6C726D')
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        List({ space: 10 }) {
          ForEach(this.items, (p: PersonItem) => {
            ListItem() {
              Column({ space: 8 }) {
                Row() {
                  Column({ space: 2 }) {
                    Text(p.name)
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#222926')
                    Text(`${p.address_building || p.community || '未填楼栋'} · ${p.phone_masked || '无电话'}`)
                      .fontSize(13)
                      .fontColor('#6C726D')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Row({ space: 8 }) {
                    Button('📞 拨号')
                      .height(34)
                      .fontSize(13)
                      .backgroundColor('#ECF7F2')
                      .fontColor('#2F7D6D')
                      .borderRadius(10)
                      .onClick(() => {
                        this.callPerson(p);
                      })
                    Button('记走访')
                      .height(34)
                      .fontSize(13)
                      .backgroundColor('#2F7D6D')
                      .fontColor('#FFFFFF')
                      .borderRadius(10)
                      .onClick(() => {
                        this.toggleVisitEditor(p.id);
                      })
                  }
                }
                .width('100%')

                if (p.next_follow_at && p.next_follow_at.length > 0) {
                  Text(`计划回访：${p.next_follow_at.substring(0, 10)}`)
                    .fontSize(12)
                    .fontColor('#A46418')
                }

                if (this.activePersonId === p.id) {
                  Column({ space: 8 }) {
                    TextArea({ placeholder: '填写本次入户/电话走访情况…', text: this.visitNote })
                      .height(80)
                      .fontSize(14)
                      .backgroundColor('#F3EFE8')
                      .borderRadius(10)
                      .onChange((val: string) => {
                        this.visitNote = val;
                      })
                    Row({ space: 8 }) {
                      Button(this.listening ? '停止' : '🎤 语音')
                        .height(38)
                        .fontSize(13)
                        .backgroundColor(this.listening ? '#BC434D' : '#ECF7F2')
                        .fontColor(this.listening ? '#FFFFFF' : '#2F7D6D')
                        .borderRadius(10)
                        .onClick(() => {
                          this.toggleVoiceNote();
                        })
                      Button('保存记录')
                        .layoutWeight(1)
                        .height(38)
                        .fontSize(14)
                        .backgroundColor('#2F7D6D')
                        .fontColor('#FFFFFF')
                        .borderRadius(10)
                        .onClick(() => {
                          this.saveVisitNote(p.id);
                        })
                    }
                    .width('100%')
                  }
                }
              }
              .padding(14)
              .width('100%')
              .backgroundColor('#FFFFFF')
              .borderRadius(14)
              .alignItems(HorizontalAlign.Start)
            }
          }, (p: PersonItem) => `${p.id}_${p.name}_${p.address_building || ''}_${p.phone_masked || ''}_${p.next_follow_at || ''}`)
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, bottom: 10 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F9F7F3')
  }
}
