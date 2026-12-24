import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { VoiceService } from '../common/VoiceService';
import { CopilotActionCard, CopilotMessage, CopilotSuggestion } from '../common/Models';

@Component
export struct CopilotTab {
  @Link activeProject: string;
  @Link activeActivity: string;
  @State messages: CopilotMessage[] = [];
  @State suggestions: CopilotSuggestion[] = [
    { label: '查缺件活动', prompt: '看看我目前有哪些活动缺材料或需要跟进' },
    { label: '生成计划书', prompt: '帮我生成一份活动计划书，我来告诉你主题和预算' },
    { label: '待跟进居民', prompt: '帮我查一下最近的待跟进居民有哪些' },
  ];
  @State inputText: string = '';
  @State sessionId: string = '';
  @State sending: boolean = false;
  @State listening: boolean = false;

  aboutToAppear(): void {
    ApiClient.getInstance().getCopilotSuggestions().then((items) => {
      if (items.length > 0) {
        this.suggestions = items;
      }
    }).catch(() => {});
  }

  private async sendMessage(raw: string): Promise<void> {
    const text = raw.trim();
    if (text.length === 0 || this.sending) {
      return;
    }
    this.inputText = '';
    this.sending = true;
    this.messages.push({
      id: `u_${Date.now()}`,
      role: 'user',
      content: text,
      cards: [],
      createdAt: Date.now(),
    });
    try {
      const resp = await ApiClient.getInstance().copilotChat(
        text,
        this.sessionId,
        this.activeProject,
        this.activeActivity
      );
      if (resp.session_id && resp.session_id.length > 0) {
        this.sessionId = resp.session_id;
      }
      if (resp.active_project && resp.active_project.length > 0) {
        this.activeProject = resp.active_project;
        if (resp.active_activity) {
          this.activeActivity = resp.active_activity;
        }
        await AppConfig.getInstance().setActiveContext(this.activeProject, this.activeActivity);
      }
      this.messages.push({
        id: `a_${Date.now()}`,
        role: 'assistant',
        content: resp.reply || '已处理。',
        cards: Array.isArray(resp.cards) ? resp.cards : [],
        createdAt: Date.now(),
      });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `发送失败：${err.message}` });
    } finally {
      this.sending = false;
    }
  }

  private async handleAction(card: CopilotActionCard, mode: 'confirm' | 'undo'): Promise<void> {
    const id = card.action_id || card.id || '';
    if (id.length === 0) {
      return;
    }
    try {
      if (mode === 'confirm') {
        await ApiClient.getInstance().confirmCopilotAction(id);
        promptAction.showToast({ message: '已确认执行' });
      } else {
        await ApiClient.getInstance().undoCopilotAction(id);
        promptAction.showToast({ message: '已撤回' });
      }
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `操作失败：${err.message}` });
    }
  }

  private async toggleVoice(): Promise<void> {
    const ctx = getContext(this) as common.Context;
    const vs = VoiceService.getInstance();
    if (!this.listening) {
      this.listening = true;
      await vs.start(ctx, (partial: string) => {
        this.inputText = partial;
      });
      promptAction.showToast({ message: '正在聆听，说完再点一次发送' });
    } else {
      this.listening = false;
      try {
        const res = await vs.stop();
        if (res.text.length > 0) {
          await this.sendMessage(res.text);
        } else {
          promptAction.showToast({ message: '未识别到清晰语音，请重试' });
        }
      } catch (e) {
        const err = e as Error;
        promptAction.showToast({ message: `语音识别失败：${err.message}` });
      }
    }
  }

  build() {
    Column() {
      Row() {
        Text('AI 副驾')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2933')
        Blank()
        if (this.activeProject.length > 0) {
          Text(this.activeActivity.length > 0 ? `${this.activeActivity}` : this.activeProject)
            .fontSize(12)
            .fontColor('#1D6F5E')
            .backgroundColor('#E8F1EE')
            .borderRadius(12)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .maxLines(1)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .backgroundColor('#FFFFFF')

      if (this.messages.length === 0) {
        Column({ space: 12 }) {
          Blank().height(36)
          Text('有什么可以帮您？')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1F2933')
          Text('直接打字或点击下方语音按钮，自动沿用您的个人习惯。')
            .fontSize(14)
            .fontColor('#6A737D')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
            ForEach(this.suggestions, (sug: CopilotSuggestion) => {
              Button(sug.label)
                .fontSize(14)
                .height(38)
                .margin(6)
                .backgroundColor('#FFFFFF')
                .fontColor('#1D6F5E')
                .border({ width: 1, color: '#CFE3DD' })
                .borderRadius(19)
                .onClick(() => {
                  this.sendMessage(sug.prompt);
                })
            })
          }
          .padding({ left: 16, right: 16, top: 8 })
          Blank()
        }
        .layoutWeight(1)
        .width('100%')
      } else {
        List({ space: 10 }) {
          ForEach(this.messages, (msg: CopilotMessage) => {
            ListItem() {
              Column({ space: 6 }) {
                Row() {
                  if (msg.role === 'user') {
                    Blank()
                  }
                  Text(msg.content)
                    .fontSize(15)
                    .lineHeight(22)
                    .fontColor(msg.role === 'user' ? '#FFFFFF' : '#1F2933')
                    .backgroundColor(msg.role === 'user' ? '#1D6F5E' : '#FFFFFF')
                    .borderRadius(14)
                    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                    .constraintSize({ maxWidth: '82%' })
                  if (msg.role === 'assistant') {
                    Blank()
                  }
                }
                .width('100%')

                ForEach(msg.cards, (c: CopilotActionCard) => {
                  Column({ space: 6 }) {
                    Text(c.title || '待确认操作')
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#1F2933')
                    if (c.summary) {
                      Text(c.summary)
                        .fontSize(13)
                        .fontColor('#5B6570')
                    }
                    Row({ space: 10 }) {
                      Button('确认执行')
                        .height(34)
                        .fontSize(13)
                        .backgroundColor('#1D6F5E')
                        .onClick(() => {
                          this.handleAction(c, 'confirm');
                        })
                      Button('撤回')
                        .height(34)
                        .fontSize(13)
                        .backgroundColor('#EDF1F4')
                        .fontColor('#5B6570')
                        .onClick(() => {
                          this.handleAction(c, 'undo');
                        })
                    }
                  }
                  .width('86%')
                  .padding(12)
                  .backgroundColor('#FFFFFF')
                  .border({ width: 1, color: '#D7E5E1' })
                  .borderRadius(12)
                  .alignItems(HorizontalAlign.Start)
                })
              }
            }
          }, (m: CopilotMessage) => m.id)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      }

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Button(this.listening ? '停止并发送' : '🎤 语音')
            .height(46)
            .fontSize(14)
            .backgroundColor(this.listening ? '#D9534F' : '#E8F1EE')
            .fontColor(this.listening ? '#FFFFFF' : '#1D6F5E')
            .borderRadius(12)
            .onClick(() => {
              this.toggleVoice();
            })

          TextInput({ placeholder: '说或输入：帮我查缺件 / 生成计划书…', text: this.inputText })
            .layoutWeight(1)
            .height(46)
            .fontSize(15)
            .backgroundColor('#F4F6F8')
            .borderRadius(12)
            .onChange((val: string) => {
              this.inputText = val;
            })

          Button(this.sending ? '…' : '发送')
            .height(46)
            .fontSize(15)
            .backgroundColor('#1D6F5E')
            .borderRadius(12)
            .enabled(!this.sending)
            .onClick(() => {
              this.sendMessage(this.inputText);
            })
        }
        .width('100%')
      }
      .padding({ left: 12, right: 12, top: 8, bottom: 10 })
      .backgroundColor('#FFFFFF')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
