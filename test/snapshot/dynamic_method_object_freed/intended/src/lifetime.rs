use std::sync::{Arc, Mutex};

type Check = Box<dyn Fn() -> bool + Send>;

static WATCHED: Mutex<Vec<Check>> = Mutex::new(Vec::new());

pub struct Lifetime;

impl Lifetime {
    pub fn watch<T: Send + Sync + 'static>(object: crate::HxRef<T>) {
        let weak = Arc::downgrade(object.as_arc_opt().expect("an object"));
        WATCHED
            .lock()
            .unwrap()
            .push(Box::new(move || weak.upgrade().is_some()));
    }

    pub fn alive() -> i32 {
        let watched = WATCHED.lock().unwrap();
        watched.iter().filter(|check| check()).count() as i32
    }
}
