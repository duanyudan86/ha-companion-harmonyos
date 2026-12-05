export interface GestureActionValues {
  swipeLeftTwo: string;
  swipeLeftThree: string;
  swipeRightTwo: string;
  swipeRightThree: string;
  swipeUpTwo: string;
  swipeUpThree: string;
  swipeDownTwo: string;
  swipeDownThree: string;
}

const SUPPORTED_GESTURE_ACTIONS: string[] = [
  'none',
  'quickbar_default',
  'quickbar_entities',
  'quickbar_devices',
  'quickbar_commands',
  'show_sidebar',
  'open_assist',
  'navigate_forward',
  'navigate_dashboard',
  'navigate_reload',
  'navigate_open_in_browser',
  'server_list',
  'server_next',
  'server_previous',
  'open_app_settings'
];

export class GestureActionPresenter {
  static defaultAction(key: string): string {
    if (key === 'swipe_up_three') {
      return 'server_list';
    }
    if (key === 'swipe_down_three') {
      return 'quickbar_default';
    }
    if (key === 'swipe_left_three') {
      return 'server_previous';
    }
    if (key === 'swipe_right_three') {
      return 'server_next';
    }
    return 'none';
  }

  static normalizeAction(value: string): string {
    const trimmed = value.trim();
    if (SUPPORTED_GESTURE_ACTIONS.indexOf(trimmed) >= 0) {
      return trimmed;
    }
    return 'none';
  }

  static value(key: string, values: GestureActionValues): string {
    if (key === 'swipe_left_two') {
      return GestureActionPresenter.normalizeAction(values.swipeLeftTwo);
    }
    if (key === 'swipe_left_three') {
      return GestureActionPresenter.normalizeAction(values.swipeLeftThree);
    }
    if (key === 'swipe_right_two') {
      return GestureActionPresenter.normalizeAction(values.swipeRightTwo);
    }
    if (key === 'swipe_right_three') {
      return GestureActionPresenter.normalizeAction(values.swipeRightThree);
    }
    if (key === 'swipe_up_two') {
      return GestureActionPresenter.normalizeAction(values.swipeUpTwo);
    }
    if (key === 'swipe_up_three') {
      return GestureActionPresenter.normalizeAction(values.swipeUpThree);
    }
    if (key === 'swipe_down_two') {
      return GestureActionPresenter.normalizeAction(values.swipeDownTwo);
    }
    if (key === 'swipe_down_three') {
      return GestureActionPresenter.normalizeAction(values.swipeDownThree);
    }
    return 'none';
  }

  static withValue(key: string, value: string, values: GestureActionValues): GestureActionValues {
    const normalized = GestureActionPresenter.normalizeAction(value);
    return {
      swipeLeftTwo: key === 'swipe_left_two' ? normalized : values.swipeLeftTwo,
      swipeLeftThree: key === 'swipe_left_three' ? normalized : values.swipeLeftThree,
      swipeRightTwo: key === 'swipe_right_two' ? normalized : values.swipeRightTwo,
      swipeRightThree: key === 'swipe_right_three' ? normalized : values.swipeRightThree,
      swipeUpTwo: key === 'swipe_up_two' ? normalized : values.swipeUpTwo,
      swipeUpThree: key === 'swipe_up_three' ? normalized : values.swipeUpThree,
      swipeDownTwo: key === 'swipe_down_two' ? normalized : values.swipeDownTwo,
      swipeDownThree: key === 'swipe_down_three' ? normalized : values.swipeDownThree
    };
  }
}
