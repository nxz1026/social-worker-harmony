import { promptAction } from '@kit.ArkUI';
import { call } from '@kit.TelephonyKit';
import { ApiClient } from '../common/ApiClient';
import { PersonItem } from '../common/Models';

@Component
export struct PeopleTab {
  @State query: string = '';
  @State onlyDue: boolean = true;
  @State items: PersonItem[] = [];
  @State loading: boolean = false;
  @State activePersonId: number = 0;
  @State visitNote: string = '';

  aboutToAppear(): void {
    this.refresh();
  }

  private async refresh(): Promise<void> {
    this.loading = true;
    try {
      this.items = await ApiClient.getInstance().listPeople(this.query, this.onlyDue);
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `加载居民失败：${err.message}` });
    } finally {
      this.loading = false;
    }
  }

  private async callPerson(p: PersonItem): Promise<void> {
    try {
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

  private async saveVisitNote(personId: number): Promise<void> {
    const content = this.visitNote.trim();
    if (content.length === 0) {
      return;
    }
    try {
      await ApiClient.getInstance().addPersonNote(personId, content);
      this.visitNote = '';
      this.activePersonId = 0;
      promptAction.showToast({ message: '走访记录已保存' });
      this.refresh();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `保存失败：${err.message}` });
    }
  }

  build() {
    Column({ space: 10 }) {
      Column({ space: 8 }) {
        Text('居民走访')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2933')
          .width('100%')

        Row({ space: 8 }) {
          TextInput({ placeholder: '搜索姓名、社区或备注…', text: this.query })
            .layoutWeight(1)
            .height(42)
            .fontSize(15)
            .backgroundColor('#F4F6F8')
            .borderRadius(10)
            .onChange((val: string) => {
              this.query = val;
            })
          Button('搜索')
            .height(42)
            .fontSize(14)
            .backgroundColor('#1D6F5E')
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
            .backgroundColor(this.onlyDue ? '#1D6F5E' : '#EDF1F4')
            .fontColor(this.onlyDue ? '#FFFFFF' : '#5B6570')
            .borderRadius(17)
            .onClick(() => {
              this.onlyDue = true;
              this.refresh();
            })
          Button('全部居民')
            .height(34)
            .fontSize(13)
            .backgroundColor(!this.onlyDue ? '#1D6F5E' : '#EDF1F4')
            .fontColor(!this.onlyDue ? '#FFFFFF' : '#5B6570')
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
            .fontColor('#6A737D')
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
                      .fontColor('#1F2933')
                    Text(`${p.community || '未填社区'} · ${p.phone_masked || '无电话'}`)
                      .fontSize(13)
                      .fontColor('#6A737D')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Row({ space: 8 }) {
                    Button('📞 拨号')
                      .height(34)
                      .fontSize(13)
                      .backgroundColor('#E8F1EE')
                      .fontColor('#1D6F5E')
                      .borderRadius(10)
                      .onClick(() => {
                        this.callPerson(p);
                      })
                    Button('记走访')
                      .height(34)
                      .fontSize(13)
                      .backgroundColor('#1D6F5E')
                      .borderRadius(10)
                      .onClick(() => {
                        this.activePersonId = this.activePersonId === p.id ? 0 : p.id;
                      })
                  }
                }
                .width('100%')

                if (p.next_follow_at) {
                  Text(`计划回访：${p.next_follow_at.substring(0, 10)}`)
                    .fontSize(12)
                    .fontColor('#8A5A00')
                }

                if (this.activePersonId === p.id) {
                  Column({ space: 8 }) {
                    TextArea({ placeholder: '填写本次入户/电话走访情况…', text: this.visitNote })
                      .height(80)
                      .fontSize(14)
                      .backgroundColor('#F4F6F8')
                      .borderRadius(10)
                      .onChange((val: string) => {
                        this.visitNote = val;
                      })
                    Button('保存记录')
                      .width('100%')
                      .height(38)
                      .fontSize(14)
                      .backgroundColor('#1D6F5E')
                      .onClick(() => {
                        this.saveVisitNote(p.id);
                      })
                  }
                }
              }
              .padding(14)
              .width('100%')
              .backgroundColor('#FFFFFF')
              .borderRadius(14)
              .alignItems(HorizontalAlign.Start)
            }
          }, (p: PersonItem) => `${p.id}`)
        }
        .layoutWeight(1)
        .padding({ left: 14, right: 14, bottom: 10 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
